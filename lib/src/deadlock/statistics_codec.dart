import 'package:luma/src/atlas/build_advice.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/deadlock/json_fields.dart';

Results _sample(Json row) {
  final total = positive(row['matches']);
  final wins = number(row['wins']);
  final losses = number(row['losses']);
  if (wins == null ||
      losses == null ||
      wins < 0 ||
      losses < 0 ||
      wins + losses > total) {
    throw const FormatException('胜负样本不一致');
  }
  return Results(total, wins, losses);
}

List<HeroSample> heroSamplesFrom(Object? value) => [
  for (final row in rows(value))
    if (number(row['matches']) != 0)
      HeroSample(
        hero: positive(row['hero_id']),
        results: _sample(row),
        kills: number(row['total_kills']),
        deaths: number(row['total_deaths']),
        assists: number(row['total_assists']),
        damage: number(row['total_player_damage']),
        souls: number(row['total_net_worth']),
      ),
];

List<EquipmentSample> equipmentSamplesFrom(Object? value) => [
  for (final row in rows(value))
    if (number(row['matches']) != 0)
      EquipmentSample(
        positive(row['item_id']),
        _sample(row),
        players: number(row['players']),
        averageBuyTime: switch (row['avg_buy_time_s']) {
          final num time when time >= 0 && time.isFinite => time.round(),
          _ => null,
        },
      ),
];

Map<int, Results> buildSamplesFrom(Object? value, int hero) => {
  for (final row in rows(value))
    if (row['hero_id'] == hero &&
        (number(row['hero_build_id']) ?? 0) > 0 &&
        number(row['matches']) != 0)
      positive(row['hero_build_id']): _sample(row),
};

Map<int, Results> firstMaxedFrom(Object? value) => {
  for (final row in rows(value))
    // null 表示在本局结束时未点满任意技能。
    if (row['ability_id'] != null) positive(row['ability_id']): _sample(row),
};

List<SkillPath> skillPathsFrom(Object? value) {
  final paths = <SkillPath>[];
  for (final row in rows(value)) {
    final ids = row['abilities'];
    if (ids is! List<dynamic> || ids.length < 15 || ids.length > 16) continue;
    final counts = <int, int>{};
    for (final id in ids.whereType<int>()) {
      if (id > 0) counts[id] = (counts[id] ?? 0) + 1;
    }
    if (counts.length != 4 ||
        counts.values.any((n) => n > 4) ||
        counts.values.fold<int>(0, (n, count) => n + count) != ids.length) {
      continue;
    }
    final times = row['avg_upgrade_times_s'];
    int? time(int i) {
      if (times is! List<dynamic> || i >= times.length) return null;
      final t = times[i];
      return t is num && t.isFinite && t >= 0 ? t.round() : null;
    }

    final scores = _sample(row);
    if (scores.total >= BuildAdvice.minimumGames) {
      paths.add(
        SkillPath([
          for (var i = 0; i < ids.length; i++)
            (id: ids[i] as int, seconds: time(i)),
        ], scores),
      );
    }
  }
  return paths..sort((a, b) => b.results.total.compareTo(a.results.total));
}

// 单个热门英雄可返回数千种路径。只缓存前八种，保留少量候选以应对技能改版。
List<Json> _compactPaths(Object? value) => [
  for (final path in skillPathsFrom(value).take(8))
    {
      'abilities': [for (final step in path.steps) step.id],
      'avg_upgrade_times_s': [for (final step in path.steps) step.seconds],
      'matches': path.results.total,
      'wins': path.results.wins,
      'losses': path.results.losses,
    },
];

List<Json> compactSamples(Object? json, String path) {
  if (path.endsWith('/ability-order-stats')) return _compactPaths(json);
  final keys = switch (path.split('/').last) {
    'hero-stats' => const [
      'hero_id',
      'total_kills',
      'total_deaths',
      'total_assists',
      'total_player_damage',
      'total_net_worth',
    ],
    'item-stats' => const ['item_id', 'players', 'avg_buy_time_s'],
    'ability-max-first-stats' => const ['ability_id'],
    'hero-build-stats' => const ['hero_id', 'hero_build_id'],
    _ => throw const FormatException('未知统计类型'),
  };
  final columns = ['matches', 'wins', 'losses', ...keys];
  final output = <Json>[];
  for (final row in rows(json)) {
    if (row['matches'] == 0) continue;
    _sample(row);
    output.add(pick(row, columns));
  }
  return output;
}
