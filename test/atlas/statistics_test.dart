import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/statistics_codec.dart';

import '../support/sample_feeds.dart';

void main() {
  final period = SampleWindow(now: DateTime.utc(2026, 1, 2, 12));
  test('英雄与装备共用版本边界，出装独立按近期活跃度取样', () async {
    final feeds = SampleFeeds();
    final api = DeadlockApi(
      ResourceCache(MemoryDocuments(), GameDocuments(feeds)),
    );
    expect(period.since, DateTime.utc(2025, 12, 27));
    final patches = PatchPeriod.from(
      (await api.updates(chinese: false).open().last).value,
      now: DateTime.utc(2026, 12, 26),
    );
    final range = MetaQuery(patches.last, ranks: RankSpan.tier(9));
    final heroes = (await api.heroStats(range).open().last).value;
    final items = (await api.equipmentStats(1, range).open().last).value;
    final guides = (await api.builds(1, period: period).open().last).value;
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
        expect(q['min_unix_timestamp'], '${period.timestamp}');
      }
    }
    expect(items.first.usage(heroes.first), 48.0);
    expect(items.first.averageBuyTime, 321);
    expect(heroes.first.averageDamage, 34672);
    expect(orderHeroes(heroes, HeroOrder.matches).first.hero, heroes.last.hero);
    expect(guides.single.id, 2772);
    final exact = (await api.builds(2, search: '#2772').open().last).value;
    expect(exact.single.hero, 1);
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
      build(4, period.since.subtract(const Duration(seconds: 1))),
      build(3, period.since),
      build(2, DateTime.utc(2026, 1, 1)),
      build(1, period.since),
      build(1, period.since),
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
    List<int> order(BuildOrder sort) => recentGuides(
      candidates,
      period,
      sort,
      catalog: shop,
    ).map((r) => r.id).toList();
    expect(
      recentGuides(
        candidates,
        period,
        BuildOrder.newest,
        catalog: shop,
        exactId: 4,
      ).single.id,
      4,
    );
    expect(order(BuildOrder.newest).first, 2);
    expect(order(BuildOrder.favorites), [3, 2, 1]);
  });
}
