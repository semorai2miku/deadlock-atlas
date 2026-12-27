import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/query.dart';

typedef BuildListing = ({List<Guide> entries, int? nextStart});

/// All-time favorites can contain entire pages of retired items. Show usable
/// builds as soon as they arrive. The next cursor counts server rows, not
/// visible cards, so auto-filling the page never skips or repeats a batch.
final class CommunityFeed implements QuerySource<BuildListing> {
  const CommunityFeed(
    this.api,
    this.catalog,
    this.hero,
    this.order,
    this.term,
    this.start,
  );

  final DeadlockApi api;
  final ItemCatalog catalog;
  final int hero;
  final BuildOrder order;
  final String term;
  final int start;
  static const _maxBatches = 3;
  static const _minCards = 12;

  @override
  Object get identity => (api, catalog, hero, order, term, start);

  @override
  Stream<Snapshot<BuildListing>> open({bool force = false}) async* {
    final id = guideId(term);
    final previous = <Guide>[];
    Snapshot<BuildListing>? last;
    for (var batch = 0; batch < _maxBatches; batch++) {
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
            order,
            catalog: catalog,
            exactId: id,
          );
          final next = id == null && result.value.hasNext
              ? offset + CommunityPage.size
              : null;
          final more =
              result.failure == null &&
              next != null &&
              batch + 1 < _maxBatches &&
              entries.length < _minCards;
          final busy = more || result.refreshing;
          last = Snapshot(
            (entries: entries, nextStart: next),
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
