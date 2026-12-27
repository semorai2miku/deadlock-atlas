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

List<BuildUse> buildUsageFrom(Object? value, int hero) {
  final samples = <int, BuildUse>{};
  for (final row in rows(value)) {
    if (row['hero_id'] != hero || (row['bucket'] ?? 0) != 0) continue;
    final id = number(row['hero_build_id']);
    if (id == null || id < 1 || id > 0xffffffff || row['matches'] == 0) {
      continue;
    }
    final results = _sample(row);
    final players = number(row['players']) ?? 0;
    if (players < 0 || players > results.total) continue;
    final next = BuildUse(hero, id, results, players);
    final previous = samples[id];
    if (previous == null || BuildUse.compare(next, previous) < 0) {
      samples[id] = next;
    }
  }
  return samples.values.toList()..sort(BuildUse.compare);
}

List<Json> compactSamples(Object? json, String path) {
  final keys = switch (path.split('/').last) {
    'hero-stats' => const [
      'hero_id',
      'total_kills',
      'total_deaths',
      'total_assists',
      'total_player_damage',
      'total_net_worth',
    ],
    'hero-build-stats' => const [
      'hero_id',
      'hero_build_id',
      'players',
      'bucket',
    ],
    'item-stats' => const ['item_id', 'players', 'avg_buy_time_s'],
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
