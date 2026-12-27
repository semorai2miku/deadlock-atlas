import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/build_advice.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/build_query.dart';
import 'package:luma/src/deadlock/statistics_codec.dart';

import '../support/sample_feeds.dart';

class _Partial extends SampleFeeds {
  @override
  Object sample(Uri uri) {
    if (uri.path.endsWith('/ability-order-stats')) {
      throw const ResourceFailure(FailureKind.unavailable, status: 504);
    }
    return super.sample(uri);
  }
}

void main() {
  const hero = HeroEntry(
    id: 72,
    name: '比利',
    alias: 'Billy',
    icon: null,
    card: null,
    skills: ['k1', 'k2', 'k3', 'k4'],
  );
  final catalog = ItemCatalog([
    for (var i = 1; i < 26; i++)
      ItemEntry(
        id: i,
        key: 'k$i',
        name: '物品$i',
        image: null,
        description: '',
        category: '武器',
        cost: 800,
        inShop: i > 4 && i != 20,
        isAbility: i <= 4,
      ),
  ]);
  const sample = HeroSample(hero: 72, results: Results(100, 48, 52));
  EquipmentSample buy(int id, int n, int? time, {int wins = 8}) =>
      EquipmentSample(id, Results(n, wins, n - wins), averageBuyTime: time);

  test('先选取常购的商店物品，再按实际均时排序，排除失效与低样本物品', () {
    final plan = BuildAdvice(
      catalog: catalog,
      hero: hero,
      sample: sample,
      purchases: [
        for (var i = 5; i <= 17; i++) buy(i, 102 - i, 2300 - i * 100),
        buy(18, 12, 940, wins: 11),
        buy(19, 22, 650, wins: 20),
        buy(20, 99, 123),
        buy(21, 100, null),
        buy(22, 9, 512),
        buy(5, 15, 800),
        buy(404, 95, 100),
      ],
      paths: const [],
      firstMaxed: const {},
    );
    expect(plan.route.map((p) => p.item.id), [for (var i = 16; i >= 5; i--) i]);
    expect(plan.options.map((p) => p.item.id), [18, 19, 17]);
    expect(plan.route.first.usage, 86);
    expect(plan.route.last.sample.averageBuyTime, 1800);
  });

  test('选购率边界不四舍五入，缺少有效分母时仍保留场次', () {
    final plan = BuildAdvice(
      catalog: catalog,
      hero: hero,
      sample: sample,
      purchases: [buy(5, 25, 301), buy(6, 24, 188), buy(7, 115, 922)],
      paths: const [],
      firstMaxed: const {},
    );
    expect(plan.route.map((p) => p.item.id), [5, 7]);
    expect(plan.route.last.usage, isNull);
    expect(plan.options.single.item.id, 6);
  });

  test('缓存只取有效的热门顺序，优先点满仅按本英雄已点满的样本计算', () {
    final feeds = SampleFeeds();
    final raw = feeds.skillOrders([1, 2, 3, 4]);
    final compact = compactSamples([
      {
        ...raw.first,
        'abilities': [1, 2, 3],
      },
      {...raw.first, 'abilities': List.filled(15, 1)},
      {
        ...raw.first,
        'abilities': [1, 2, 3, 4, ...List.filled(11, null)],
      },
      for (var n = 0; n < 9; n++)
        {...raw.last, 'players': 17, 'matches': 360 + n},
      ...raw,
    ], '/v1/analytics/ability-order-stats');
    expect(compact, hasLength(8));
    expect(compact.first.containsKey('players'), isFalse);
    final paths = skillPathsFrom(compact);
    expect(paths.first.results.total, 580);
    expect(paths.first.steps.first.seconds, 13);
    final plan = BuildAdvice(
      catalog: catalog,
      hero: hero,
      sample: sample,
      purchases: [buy(5, 50, 103), buy(7, 20, 245)],
      paths: [
        ...skillPathsFrom(feeds.skillOrders([1, 2, 3, 25])),
        ...paths,
      ],
      firstMaxed: firstMaxedFrom(feeds.priorities([1, 2, 3, 4]))
        ..[80] = const Results(100, 91, 9),
    );
    expect(plan.paths, hasLength(3));
    expect(plan.priority.map((r) => r.skill), [1, 2, 3, 4]);
    expect(plan.priority.first.share, closeTo(6040 / 96, 0.001));
    final copy = plan.save(hero: 72, name: '测试', path: plan.paths.first);
    final entry = SavedGuide.fromJson(jsonDecode(jsonEncode(copy.toJson())))!;
    expect(entry.id, isNegative);
    expect(entry.sections.first.items, [5]);
    expect(entry.sections.last.items, [7]);
    expect(entry.sequence.take(4), [1, 1, 2, 3]);
    expect(entry.unlocks, [1, 2, 3, 4]);
    expect(entry.levels, hasLength(11));
    final older = copy.toJson()..remove('sequence');
    expect(SavedGuide.fromJson(older)!.sequence, isEmpty);
  });

  test('四项聚合使用同一版本和段位，复查先命中缓存，技能请求错误不抹掉装备', () async {
    for (final fixture in [SampleFeeds(), _Partial()]) {
      final api = DeadlockApi(
        ResourceCache(MemoryDocuments(), GameDocuments(fixture)),
      );
      final periods = PatchPeriod.from(
        (await api.updates(chinese: false).open().last).value,
        now: DateTime.utc(2026, 12, 26),
      );
      final range = MetaQuery(
        periods.last,
        ranks: RankSpan.tier(9),
        mode: MetaMode.ranked,
      );
      final query = BuildQuery(api, 72, range);
      final states = await query.open().toList();
      expect(states.last.refreshing, isFalse);
      expect(states.last.value.items, hasLength(2));
      expect(states.last.value.firstMaxed, hasLength(4));
      expect(fixture.requests, hasLength(5));
      for (final uri in fixture.requests.skip(1)) {
        final q = uri.queryParameters;
        expect(q['match_mode'], 'ranked');
        expect(q['min_unix_timestamp'], '${range.period.minTimestamp}');
        expect(q['max_unix_timestamp'], '${range.period.maxTimestamp}');
        expect(q['min_average_badge'], '91');
        expect(q['max_average_badge'], '96');
        if (uri.path.contains('ability-')) expect(q['hero_id'], '72');
      }
      if (fixture is _Partial) {
        expect(states.last.value.paths, isNull);
        expect(states.last.failure?.status, 504);
      } else {
        expect(states.last.value.paths, hasLength(3));
        expect(states.last.failure, isNull);
        await query.open().last;
        expect(fixture.requests, hasLength(5));
      }
    }
  });
}
