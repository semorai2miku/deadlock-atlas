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
    final builds = (await api.buildStats(1, period).open().last).value;
    final guides = (await api.builds(1, period: period).open().last).value;
    await api.heroStats(range).open().last;
    expect(feeds.requests, hasLength(5));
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
      } else if (uri.path.endsWith('/builds') ||
          uri.path.endsWith('hero-build-stats')) {
        expect(q['min_unix_timestamp'], '${period.timestamp}');
      }
    }
    expect(items.first.usage(heroes.first), 48.0);
    expect(items.first.averageBuyTime, 321);
    expect(heroes.first.averageDamage, 34672);
    expect(orderHeroes(heroes, HeroOrder.matches).first.hero, heroes.last.hero);
    expect(builds[guides.single.id]?.total, 1150);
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
    expect(
      buildSamplesFrom([
        {
          'hero_id': 3,
          'hero_build_id': 5,
          'matches': 20,
          'wins': 11,
          'losses': 9,
        },
      ], 7),
      isEmpty,
    );
  });

  test('过期和未知时间的出装不进推荐，实战场次优先于收藏数', () {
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
    List<int> order(BuildOrder sort) => recentGuides(
      candidates,
      const {1: Results(300, 140, 160), 2: Results(80, 20, 60)},
      period,
      sort,
    ).map((r) => r.guide.id).toList();
    expect(order(BuildOrder.popular), [1, 2, 3]);
    expect(order(BuildOrder.newest).first, 2);
    expect(order(BuildOrder.favorites), [3, 2, 1]);
  });
}
