import 'dart:convert';

import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/dashboard.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/navigation.dart';

/// 本地保存出装副本。远端更新和清理公开缓存都不覆盖用户修改。
final class SavedGuide {
  const SavedGuide(
    this.hero,
    this.id,
    this.name,
    this.note,
    this.sections, {
    this.author,
    this.unlocks = const [],
    this.levels = const [],
    this.steps = const [],
  });
  factory SavedGuide.draft(int hero, String name, List<GuideSection> groups) =>
      SavedGuide(
        hero,
        -DateTime.now().microsecondsSinceEpoch,
        name,
        '',
        groups,
      );

  bool get hasLegacyOrder =>
      steps.isEmpty && (unlocks.isNotEmpty || levels.isNotEmpty);

  factory SavedGuide.copy(Guide guide) => SavedGuide(
    guide.hero,
    guide.id,
    guide.title,
    guide.note,
    guide.sections,
    author: guide.author,
    unlocks: guide.unlocks,
    levels: guide.levels,
    steps: guide.steps,
  );

  final int hero;
  final int id;
  final int? author;
  final String name;
  final String note;
  final List<GuideSection> sections;
  final List<int> unlocks;
  final List<int> levels;
  final List<GuideStep> steps;

  Map<String, Object> toJson() => {
    'hero': hero,
    'id': id,
    'author': ?author,
    'name': name,
    'note': note,
    'unlocks': unlocks,
    'levels': levels,
    if (steps.isNotEmpty)
      'steps': [
        for (final step in steps) [step.skill, step.cost],
      ],
    'sections': [
      for (final section in sections)
        {
          'name': section.name,
          'items': section.items,
          'note': section.note,
          if (section.optional) 'optional': true,
        },
    ],
  };

  static SavedGuide? fromJson(Object? value) {
    if (value case {
      'hero': final int hero,
      'id': final int id,
      'name': final String name,
      'note': final String note,
      'sections': final List<dynamic> sections,
    }) {
      final result = <GuideSection>[];
      for (final part in sections) {
        if (part case {
          'name': final String title,
          'items': final List<dynamic> entries,
          'note': final String info,
        }) {
          result.add(
            GuideSection(
              title,
              entries.whereType<int>().toList(),
              info,
              optional:
                  part is Map<String, dynamic> && part['optional'] == true,
            ),
          );
        }
      }
      List<int> abilities(String field) => switch (value[field]) {
        final List<dynamic> list => list.whereType<int>().take(24).toList(),
        _ => const [],
      };
      return SavedGuide(
        hero,
        id,
        name,
        note,
        result,
        author: switch (value['author']) {
          final int account when id > 0 && PlayerId.valid(account) => account,
          _ => null,
        },
        unlocks: abilities('unlocks'),
        levels: abilities('levels'),
        steps: [
          if (value['steps'] case final List<dynamic> rows)
            for (final row in rows.take(16))
              if (row case [final int skill, final int cost])
                (skill: skill, cost: cost),
        ],
      );
    }
    return null;
  }
}

final class Library {
  const Library({
    this.linkedAccount,
    this.recent = const [],
    this.guides = const [],
    this.bookmarks = const [],
    this.bottomLayout = const BottomLayout.defaults(),
    this.dashboard = const Dashboard.defaults(),
  });
  final int? linkedAccount;
  final List<int> recent;
  final List<SavedGuide> guides;

  /// A bookmark caches the last published content for offline reading. Edits
  /// only affect guides, even when the two entries have the same hero and ID.
  final List<SavedGuide> bookmarks;
  bool get hasBuilds => guides.isNotEmpty || bookmarks.isNotEmpty;
  final Dashboard dashboard;
  final BottomLayout bottomLayout;

  // 保存的是整数数组。扣除清空后仍保留的空数组两字节。
  int get recentBytes => jsonEncode(recent).length - 2;

  Library _replace({
    List<int>? recent,
    List<SavedGuide>? guides,
    List<SavedGuide>? bookmarks,
    Dashboard? dashboard,
    BottomLayout? bottomLayout,
  }) => Library(
    linkedAccount: linkedAccount,
    recent: recent ?? this.recent,
    guides: guides ?? this.guides,
    bookmarks: bookmarks ?? this.bookmarks,
    dashboard: dashboard ?? this.dashboard,
    bottomLayout: bottomLayout ?? this.bottomLayout,
  );

  Library clearRecent() => _replace(recent: const []);

  Library link(int? id) => Library(
    dashboard: dashboard,
    bottomLayout: bottomLayout,
    linkedAccount: id,
    recent: recent.where((v) => v != id).toList(),
    guides: guides,
    bookmarks: bookmarks,
  );

  Library remember(int id) => _replace(
    recent: <int>{
      id,
      ...recent,
    }.where((v) => v != linkedAccount).take(8).toList(),
  );

  Library forget(int id) =>
      _replace(recent: recent.where((e) => e != id).toList());

  Library put(SavedGuide entry, {bool remove = false}) =>
      _replace(guides: _update(guides, entry, remove));

  Library bookmark(SavedGuide original, {bool remove = false}) {
    if (original.id <= 0) throw ArgumentError.value(original.id, 'id');
    return _replace(bookmarks: _update(bookmarks, original, remove));
  }

  static List<SavedGuide> _update(
    List<SavedGuide> list,
    SavedGuide entry,
    bool remove,
  ) => List.unmodifiable([
    if (!remove) entry,
    ...list.where((e) => e.hero != entry.hero || e.id != entry.id),
  ]);

  bool bookmarked(int hero, int id) =>
      bookmarks.any((e) => e.hero == hero && e.id == id);

  Library setBottomLayout(BottomLayout value) => _replace(bottomLayout: value);

  Library arrange(Dashboard layout) => _replace(dashboard: layout);

  SavedGuide? find(int hero, int id) =>
      guides.where((e) => e.hero == hero && e.id == id).firstOrNull;
}

final class LocalLibrary {
  const LocalLibrary(this.store);
  final PreferenceStore store;
  static const key = 'atlas.library.v1';

  Future<Library> load() async {
    final body = await store.read(key);
    if (body == null) return const Library();
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('无法读取本机资料');
    }
    final id = decoded['linkedAccount'];
    List<SavedGuide> builds(String field) {
      final entries = decoded[field];
      if (entries is! List) return const [];
      final seen = <(int, int)>{};
      return [
        for (final entry
            in entries.map(SavedGuide.fromJson).whereType<SavedGuide>())
          if ((field != 'bookmarks' || entry.id > 0) &&
              seen.add((entry.hero, entry.id)))
            entry,
      ];
    }

    return Library(
      dashboard: Dashboard.fromJson(decoded['dashboard']),
      bottomLayout: BottomLayout.fromJson(decoded['bottomLayout']),
      linkedAccount: id is int && PlayerId.valid(id) ? id : null,
      recent: switch (decoded['recent']) {
        final List<dynamic> entries =>
          entries
              .whereType<int>()
              .where(PlayerId.valid)
              .where((value) => value != id)
              .toSet()
              .take(8)
              .toList(),
        _ => const [],
      },
      guides: builds('guides'),
      bookmarks: builds('bookmarks'),
    );
  }

  Future<void> save(Library value) => store.write(
    key,
    jsonEncode({
      'linkedAccount': value.linkedAccount,
      'recent': value.recent,
      'guides': value.guides,
      if (value.bookmarks.isNotEmpty) 'bookmarks': value.bookmarks,
      'dashboard': value.dashboard,
      'bottomLayout': value.bottomLayout,
    }),
  );
}
