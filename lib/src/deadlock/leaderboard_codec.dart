import 'package:luma/src/atlas/leaderboard.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/deadlock/json_fields.dart';

List<Json> compactSeasons(Object? data) => [
  for (final row in rows(data))
    if (row['ranked_type'] == 'normal')
      {
        'name': plain(row['name']),
        'intervals': [
          for (final interval in rows(row['intervals'] ?? const []))
            pick(interval, const [
              'interval',
              'start_timestamp',
              'end_timestamp',
            ]),
        ],
      },
];

List<LadderPeriod> periodsFrom(Object? data, {DateTime? now}) {
  final stamp = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
  final periods = <int, LadderPeriod>{};
  for (final row in rows(data)) {
    final name = plain(row['name']).replaceFirstMapped(
      RegExp(r'^测试赛季\s*(\d+)$'),
      (match) => '测试赛季 ${match[1]}',
    );
    if (name.isEmpty) continue;
    final intervals = rows(row['intervals'] ?? const []);
    for (final span in intervals) {
      final start = number(span['start_timestamp']);
      final end = number(span['end_timestamp']);
      if (start == null ||
          start <= 0 ||
          start > stamp ||
          end == null ||
          end <= start) {
        continue;
      }
      final index = number(span['interval']);
      periods[start] = (
        label: intervals.length > 1 && index != null ? '$name · $index' : name,
        start: start,
        end: end <= stamp ? end : null,
      );
    }
  }
  return periods.values.toList()..sort((a, b) => b.start.compareTo(a.start));
}

List<Json> compactLadder(Object? value) {
  final reduced = [
    for (final row in rows(value))
      pick(row, const [
        'rank',
        'account_id',
        'badge',
        'value',
        'matches',
        'badge_progress',
        'badge_progress_max',
      ]),
  ];
  ladderFrom(reduced);
  return reduced;
}

List<LadderEntry> ladderFrom(Object? data) {
  final result = <LadderEntry>[];
  final ids = <int>{};
  final entries = rows(data);
  for (final row in entries) {
    final position = number(row['rank']);
    final account = number(row['account_id']);
    final badge = number(row['badge']);
    final value = row['value'];
    final matches = number(row['matches']);
    if (position == null ||
        position <= 0 ||
        position > 0xffffffff ||
        account == null ||
        !PlayerId.valid(account) ||
        badge == null ||
        !PlayerRank.validBadge(badge) ||
        value is! num ||
        !value.isFinite ||
        value < 0 ||
        matches == null ||
        matches < LadderFilter.minimum ||
        !ids.add(account)) {
      continue;
    }
    result.add(
      LadderEntry(
        position: position,
        account: account,
        rank: PlayerRank(badge ~/ 10, badge % 10, null),
        points: value.round(),
        matches: matches,
        progress: number(row['badge_progress']),
        span: number(row['badge_progress_max']),
      ),
    );
  }
  if (entries.isNotEmpty &&
      result.isEmpty &&
      !entries.every((row) => row['badge'] == 0)) {
    throw const FormatException('缺少可识别的玩家排行');
  }
  return result..sort((a, b) => a.position.compareTo(b.position));
}

/// 只保留请求账号的汇总。丢弃逐场比赛编号、服务器历史等排行榜不使用的字段。
List<Json> compactLadderDetails(
  Object? data,
  String? accounts, {
  required bool regions,
}) {
  final allowed = accounts?.split(',').toSet() ?? const <String>{};
  return [
    for (final row in rows(data))
      if (allowed.contains(row['account_id'].toString()))
        pick(
          row,
          regions
              ? const ['account_id', 'region']
              : const ['account_id', 'hero_id', 'matches_played', 'wins'],
        ),
  ];
}

Map<int, LadderForm> ladderFormsFrom(Object? data) {
  final records = <int, Map<int, Results>>{};
  for (final row in rows(data)) {
    final account = number(row['account_id']);
    final hero = number(row['hero_id']);
    final games = number(row['matches_played']);
    final wins = number(row['wins']);
    if (account == null ||
        !PlayerId.valid(account) ||
        hero == null ||
        hero <= 0 ||
        games == null ||
        games <= 0 ||
        wins == null ||
        wins < 0 ||
        wins > games) {
      continue;
    }
    (records[account] ??= {})[hero] = Results(games, wins, games - wins);
  }
  return records.map(
    (account, values) => MapEntry(account, LadderForm(values)),
  );
}

Map<int, LadderRegion> ladderRegionsFrom(Object? data) => {
  for (final row in rows(data))
    if (number(row['account_id']) case final int account
        when PlayerId.valid(account))
      if (row['region'] case final String code when code.isNotEmpty)
        account: _region(code),
};

/// 公开接口返回的是近期主要服务器集群，不推测玩家所在地。
LadderRegion _region(String code) {
  final cluster = code.toLowerCase().replaceFirst(RegExp(r'^(dpkt-|mp_)+'), '');
  if (cluster.startsWith('us_')) return LadderRegion.northAmerica;
  if (cluster.startsWith('eu_')) return LadderRegion.europe;
  return switch (cluster) {
    'asia' ||
    'hong_kong' ||
    'singapore' ||
    'seoul' ||
    'japan' ||
    'india' ||
    'china' ||
    'dubai' ||
    'taiwan' ||
    'tokyo' => LadderRegion.asia,
    'europe' ||
    'london' ||
    'poland' ||
    'spain' ||
    'stockholm' ||
    'helsinki' ||
    'frankfurt' ||
    'vienna' ||
    'falkenstein' ||
    'paris' ||
    'russia' => LadderRegion.europe,
    'north_america' || 'canada' => LadderRegion.northAmerica,
    'south_america' ||
    'peru' ||
    'chile' ||
    'argentina' ||
    'brazil' => LadderRegion.southAmerica,
    'australia' || 'oceania' => LadderRegion.oceania,
    'south_africa' => LadderRegion.africa,
    _ => LadderRegion.other,
  };
}
