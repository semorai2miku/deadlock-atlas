import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/query.dart';

final class BuildListing {
  const BuildListing(
    this.entries,
    this.nextStart, {
    this.usage = const {},
    this.fallback = false,
  });
  final List<Guide> entries;
  final int? nextStart;
  final Map<int, BuildUse> usage;
  final bool fallback;
}

/// Each page advances over raw candidates, including deleted and retired
/// guides. Never use a filtered list index as the next server cursor.
final class CommunityFeed implements QuerySource<BuildListing> {
  const CommunityFeed(
    this.api,
    this.catalog,
    this.hero,
    this.order,
    this.term,
    this.start, {
    this.character,
    this.browsingFallback = false,
  });

  final DeadlockApi api;
  final ItemCatalog catalog;
  final int hero;
  final BuildOrder order;
  final String term;
  final int start;
  final HeroEntry? character;
  final bool browsingFallback;

  Set<int> get _skills {
    final keys = character?.skills;
    if (keys == null || keys.isEmpty || character?.id != hero) return const {};
    final known = {
      for (final key in keys)
        if (catalog.byName[key] case final entry? when entry.isAbility)
          entry.id,
    };
    // A partial offline hero catalog cannot prove an ability is obsolete.
    return known.length == keys.length ? known : const {};
  }

  @override
  Object get identity =>
      (api, catalog, hero, order, term, start, character, browsingFallback);

  @override
  Stream<Snapshot<BuildListing>> open({bool force = false}) async* {
    final popular = order == BuildOrder.popular && term.trim().isEmpty;
    if (popular && !browsingFallback) {
      var delivered = false;
      try {
        await for (final page in _byUsage(force)) {
          delivered = true;
          yield page;
        }
        if (delivered || start > 0) return;
      } on ResourceFailure {
        // A favorites offset cannot be used to continue a popular page.
        if (delivered || start > 0) rethrow;
      }
    }
    yield* _browse(force, fallback: popular);
  }

  Stream<Snapshot<BuildListing>> _byUsage(bool force) async* {
    final stats = await api.buildUsage(hero).open(force: force).last;
    final samples = stats.value;
    final skills = _skills;
    if (start >= samples.length) {
      if (start != 0) {
        yield Snapshot(const BuildListing([], null), stats.checkedAt);
      }
      return;
    }
    final usage = <int, BuildUse>{};
    var previous = <Guide>[];
    Snapshot<BuildListing>? last;
    for (var batch = 0; batch < CommunityPage.maxBatches; batch++) {
      final offset = start + batch * CommunityPage.batch;
      final window = samples.skip(offset).take(CommunityPage.batch).toList();
      for (final sample in window) {
        usage[sample.id] = sample;
      }
      final end = offset + window.length;
      final next = end < samples.length ? end : null;
      final query = api.publishedBuilds(hero, window.map((row) => row.id));
      try {
        await for (final response in query.open(force: force)) {
          final available = communityGuides(
            [...previous, ...response.value],
            BuildOrder.popular,
            catalog: catalog,
            usage: usage,
            skills: skills,
          );
          final more =
              response.failure == null &&
              next != null &&
              batch + 1 < CommunityPage.maxBatches &&
              available.length < 8;
          final busy = more || response.refreshing;
          if (available.isNotEmpty || (!busy && (start > 0 || next != null))) {
            last = Snapshot(
              BuildListing(available, next, usage: Map.unmodifiable(usage)),
              stats.checkedAt.isBefore(response.checkedAt)
                  ? stats.checkedAt
                  : response.checkedAt,
              failure: response.failure ?? stats.failure,
              refreshing: busy,
            );
            yield last;
          }
          if (!busy) return;
          if (!response.refreshing) previous = available;
        }
      } on ResourceFailure catch (error) {
        if (last == null) rethrow;
        yield Snapshot(last.value, last.checkedAt, failure: error);
        return;
      }
    }
  }

  /// Look up original names and IDs directly, even without public samples.
  /// By favorites we can encounter entire pages of retired items.
  Stream<Snapshot<BuildListing>> _browse(
    bool force, {
    required bool fallback,
  }) async* {
    final sort = order == BuildOrder.newest ? order : BuildOrder.favorites;
    final skills = _skills;
    final id = guideId(term);
    final previous = <Guide>[];
    Snapshot<BuildListing>? last;
    for (var batch = 0; batch < CommunityPage.maxBatches; batch++) {
      final offset = start + batch * CommunityPage.size;
      final query = api.builds(
        hero,
        newest: order == BuildOrder.newest,
        search: term,
        start: offset,
      );
      try {
        await for (final result in query.open(force: force)) {
          final entries = communityGuides(
            [...previous, ...result.value.entries],
            sort,
            preferredHero: hero,
            skills: skills,
            catalog: catalog,
            exactId: id,
          );
          final next = id == null && result.value.hasNext
              ? offset + CommunityPage.size
              : null;
          final more =
              result.failure == null &&
              next != null &&
              batch + 1 < CommunityPage.maxBatches &&
              entries.length < CommunityPage.batch;
          final busy = more || result.refreshing;
          last = Snapshot(
            BuildListing(entries, next, fallback: fallback),
            result.checkedAt,
            refreshing: busy,
            failure: result.failure,
          );
          if (!busy || entries.isNotEmpty) yield last;
          if (!busy) return;
          if (!result.refreshing) {
            previous
              ..clear()
              ..addAll(entries);
          }
        }
      } on ResourceFailure catch (error) {
        if (last == null || last.value.entries.isEmpty) rethrow;
        yield Snapshot(last.value, last.checkedAt, failure: error);
        return;
      }
    }
  }
}
