import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/codec.dart';
import 'package:luma/src/deadlock/community_feed.dart';
import 'package:luma/src/deadlock/statistics_codec.dart';

import '../support/sample_feeds.dart';

class _HistoricBuilds extends SampleFeeds {
  bool failNext = false;
  int usableUntil = 1;
  @override
  Object sample(Uri uri) {
    if (!uri.path.endsWith('/builds')) return super.sample(uri);
    final start = int.parse(uri.queryParameters['start'] ?? '0');
    if (start >= CommunityPage.size && failNext) {
      throw const ResourceFailure(FailureKind.unavailable);
    }
    return [
      for (int i = 0; i <= CommunityPage.size; i++)
        {
          'num_favorites': 2000 - start - i,
          'hero_build': {
            'hero_build_id': start + i + 1,
            'hero_id': 1,
            'name': 'A',
            'details': {
              'mod_categories': [
                {
                  'name': 'Core',
                  'mods': [
                    {
                      'ability_id':
                          i < usableUntil || (usableUntil > 0 && start > 0)
                          ? 2
                          : 90001,
                    },
                  ],
                },
              ],
            },
          },
        },
    ];
  }
}

void main() {
  test('热门出装按原始偏移续取，后续失败保留已显示方案，连续空页限制请求', () async {
    for (final mode in ['mixed', 'fail', 'empty']) {
      final client = _HistoricBuilds()
        ..failNext = mode == 'fail'
        ..usableUntil = mode == 'empty' ? 0 : 1;
      final api = DeadlockApi(
        ResourceCache(MemoryDocuments(), GameDocuments(client)),
      );
      final catalog = (await api.items().open().last).value;
      client.requests.clear();
      final events = await CommunityFeed(
        api,
        catalog,
        1,
        BuildOrder.favorites,
        '',
        0,
      ).open().toList();
      final last = events.last;
      expect(last.refreshing, isFalse);
      expect(client.requests.map((e) => e.queryParameters['start']), [
        null,
        '100',
        if (mode == 'empty') '200',
      ]);
      if (mode == 'mixed') {
        expect(events.first.value.entries.single.id, 1);
        expect(last.value.entries.map((e) => e.id), [
          1,
          for (var i = 101; i <= 200; i++) i,
        ]);
        expect(last.value.nextStart, 200);
      } else if (mode == 'empty') {
        expect(last.value.entries, isEmpty);
        expect(last.value.nextStart, 300);
      } else {
        expect(last.value.entries.single.id, 1);
        expect(last.value.nextStart, 100);
        expect(last.failure?.kind, FailureKind.unavailable);
      }
    }
  });

  test('作者原名、游戏分组标识和混合语种原样进入社区列表与收藏', () {
    const original = 'Billy <lane> 雨 & Чай 🐐';
    const headings = [
      '#Citadel_HeroBuilds_EarlyGame',
      '早め / EARLY',
      'A < B > C',
    ];
    final guide = guidesFrom([
      {
        'hero_build': {
          'hero_build_id': 82,
          'hero_id': 72,
          'name': original,
          'details': {
            'mod_categories': [
              for (final name in headings)
                {
                  'name': name,
                  'mods': [
                    {'ability_id': 81},
                  ],
                },
            ],
          },
        },
      },
    ], 72).entries.single;
    final saved = SavedGuide.fromJson(SavedGuide.copy(guide).toJson())!;
    expect(guide.title, original);
    expect(saved.name, original);
    expect(saved.sections.map((g) => g.name), headings);
  });

  test('当前整页都已失效仍能翻页，最后一页不多出空页', () {
    final rows = List.generate(
      CommunityPage.size + 1,
      (i) => {
        'hero_build': {
          'hero_id': 1,
          'hero_build_id': i + 1,
          'development_build': true,
        },
      },
    );
    final page = guidesFrom(rows, 1);
    expect(page.entries, isEmpty);
    expect(page.hasNext, isTrue);
    expect(
      guidesFrom(rows.take(CommunityPage.size).toList(), 1).hasNext,
      isFalse,
    );
  });
  final reference = DateTime.utc(2025, 12, 27);
  test('英雄与装备共用版本边界，社区出装按总收藏取样且不带时间边界', () async {
    final feeds = SampleFeeds();
    final api = DeadlockApi(
      ResourceCache(MemoryDocuments(), GameDocuments(feeds)),
    );
    final patches = PatchPeriod.from(
      (await api.updates(chinese: false).open().last).value,
      now: DateTime.utc(2026, 12, 26),
    );
    final range = MetaQuery(patches.last, ranks: RankSpan.tier(9));
    final heroes = (await api.heroStats(range).open().last).value;
    final items = (await api.equipmentStats(1, range).open().last).value;
    final guides = (await api.builds(1).open().last).value.entries;
    await api.heroStats(range).open().last;
    expect(feeds.requests, hasLength(4));
    for (final uri in feeds.requests) {
      final q = uri.queryParameters;
      if (uri.path.endsWith('/hero-stats') ||
          uri.path.endsWith('/item-stats')) {
        expect(
          q['min_unix_timestamp'],
          '${DateTime.utc(2026, 12, 19, 4).millisecondsSinceEpoch ~/ 1000}',
        );
        expect(
          q['max_unix_timestamp'],
          '${DateTime.utc(2026, 12, 23, 14).millisecondsSinceEpoch ~/ 1000}',
        );
        expect(q['min_average_badge'], '91');
        expect(q['max_average_badge'], '96');
        expect(q['game_mode'], 'normal');
        expect(q['match_mode'], 'ranked,unranked');
      } else if (uri.path.endsWith('/builds')) {
        expect(q.keys.where((k) => k.contains('timestamp')), isEmpty);
        expect(q['sort_by'], 'favorites');
        expect(q['sort_direction'], 'desc');
        expect(q['only_latest'], 'true');
      }
    }
    expect(items.first.usage(heroes.first), 48.0);
    expect(items.first.averageBuyTime, 321);
    expect(heroes.first.averageDamage, 34672);
    expect(orderHeroes(heroes, HeroOrder.matches).first.hero, heroes.last.hero);
    expect(guides.single.id, 2772);
    expect(guides.single.favorites, 621);
    final exact = (await api.builds(2, search: '#2772').open().last).value;
    expect(exact.entries.single.hero, 1);
    final query = feeds.requests.last.queryParameters;
    expect(query['build_id'], '2772');
    expect(query.containsKey('hero_id'), isFalse);
    expect(query.containsKey('min_unix_timestamp'), isFalse);
  });

  test('使用率不外推，未知场均和无效统计有明确处理', () {
    const sample = HeroSample(hero: 7, results: Results(20, 11, 9));
    expect(const EquipmentSample(1, Results(21, 11, 10)).usage(sample), isNull);
    expect(sample.kda, isNull);
    expect(sample.averageSouls, isNull);
    expect(
      () => heroSamplesFrom([
        {'hero_id': 2, 'wins': 9, 'losses': 2, 'matches': 10},
      ]),
      throwsFormatException,
    );
  });

  test('社区出装只按收藏或更新时间排序，不改变分组，精确 ID 可查旧方案', () {
    Guide build(int id, DateTime? time) => Guide(
      id: id,
      hero: 1,
      title: '方案',
      note: '',
      updated: time,
      favorites: id * 7,
      sections: const [
        GuideSection('开局', [7], ''),
      ],
    );
    final candidates = [
      build(5, null),
      build(4, reference.subtract(const Duration(seconds: 1))),
      build(3, reference),
      build(2, DateTime.utc(2026, 1, 1)),
      build(1, reference),
      build(1, reference),
    ];
    final shop = ItemCatalog([
      const ItemEntry(
        id: 7,
        key: 'active',
        name: '装备',
        image: null,
        description: '',
        category: '武器',
        cost: 800,
        inShop: true,
      ),
    ]);
    List<int> order(BuildOrder sort) => communityGuides(
      candidates,
      sort,
      catalog: shop,
    ).map((r) => r.id).toList();
    expect(
      communityGuides(
        candidates,
        BuildOrder.newest,
        catalog: shop,
        exactId: 4,
      ).single.id,
      4,
    );
    expect(order(BuildOrder.newest).first, 2);
    expect(order(BuildOrder.favorites), [5, 4, 3, 2, 1]);
    expect(order(BuildOrder.newest).last, 5);
  });
}
