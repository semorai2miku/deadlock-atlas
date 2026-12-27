import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/reports.dart';
import 'package:luma/src/deadlock/json_fields.dart';

DateTime matchTime(Object? value) =>
    instant(value) ?? (throw const FormatException('对局时间无效'));
int? _team(Object? value) => switch (value) {
  'Team0' || 0 => 0,
  'Team1' || 1 => 1,
  _ => null,
};

/// 乱斗和匹配可能具有同一 match_mode，必须先区分 game_mode。
MatchKind kindFrom(Object? match, Object? game) {
  if (game == 4 ||
      game == 'StreetBrawl' ||
      game == 'Street_Brawl' ||
      game == 'street_brawl') {
    return MatchKind.brawl;
  }
  if (game != null && game != 1 && game != 'Normal' && game != 'normal') {
    return MatchKind.other;
  }
  return switch (match) {
    4 || 'Ranked' || 'ranked' => MatchKind.ranked,
    1 || 'Unranked' || 'unranked' => MatchKind.casual,
    2 || 'PrivateLobby' || 'private_lobby' => MatchKind.custom,
    3 || 'CoopBot' || 'coop_bot' => MatchKind.bots,
    _ => MatchKind.other,
  };
}

const combatFields = [
  'player_damage',
  'boss_damage',
  'shots_hit',
  'shots_missed',
  'hero_bullets_hit',
  'hero_bullets_hit_crit',
];

CombatStats combatStats(Json row) => CombatStats(
  damage: number(row['player_damage']),
  objective: number(row['boss_damage']),
  hit: number(row['shots_hit']),
  missed: number(row['shots_missed']),
  heroHits: number(row['hero_bullets_hit']),
  criticalHits: number(row['hero_bullets_hit_crit']),
);

List<Json> _records(Object? data) => rows(data ?? const []);

/// 只存复盘用的数值与资源编号。忽略位置、语音、录像和其他扩展字段。
List<Json> compactReports(Object? data) => [
  for (final m in rows(data))
    {
      ...pick(m, const [
        'match_id',
        'start_time',
        'duration_s',
        'match_mode',
        'game_mode',
        'winning_team',
        'not_scored',
        'team_score',
      ]),
      'objectives': [
        for (final target in _records(m['objectives']))
          pick(target, const ['team', 'team_objective', 'destroyed_time_s']),
      ],
      'mid_boss': [
        for (final boss in _records(m['mid_boss']))
          pick(boss, const ['team_killed', 'team_claimed', 'destroyed_time_s']),
      ],
      'players': [
        for (final p in _records(m['players']))
          {
            ...pick(p, const [
              'account_id',
              'player_slot',
              'hero_id',
              'player_rank_initial_display_rank',
              'team',
              'player_level',
              'kills',
              'deaths',
              'assists',
              'net_worth',
              'last_hits',
              'denies',
              'stats_time_stamp_s',
              'stats_net_worth',
              'stats_player_damage',
            ]),
            'final_stats': pick(fields(p['final_stats']), const [
              ...combatFields,
              'player_damage_taken',
              'player_healing',
              'teammate_healing',
              'player_barriering',
              'damage_mitigated',
              'bullet_kills',
              'ability_kills',
              'melee_kills',
            ]),
            'items': [
              for (final item in _records(p['items']))
                pick(item, const [
                  'item_id',
                  'game_time_s',
                  'sold_time_s',
                  'upgrade_id',
                  'imbued_ability_id',
                ]),
            ],
            'death_details': [
              for (final death in _records(p['death_details']))
                pick(death, const [
                  'game_time_s',
                  'killer_player_slot',
                  'death_duration_s',
                ]),
            ],
          },
      ],
    },
];

int? _nonnegative(Object? value) => value is int && value >= 0 ? value : null;
int? _nonzero(Object? value) => value is int && value > 0 ? value : null;

int? _at(Object? data, int index) =>
    data is List && index < data.length ? _nonnegative(data[index]) : null;

Map<int, PlayerSample> _samples(Json player) {
  final times = player['stats_time_stamp_s'];
  if (times is! List) return const {};
  return {
    for (var i = 0; i < times.length; i++)
      if (_nonnegative(times[i]) case final int time)
        time: (
          souls: _at(player['stats_net_worth'], i),
          damage: _at(player['stats_player_damage'], i),
        ),
  };
}

Participant _participant(Json player) {
  final stats = fields(player['final_stats']);
  final account = number(player['account_id']);
  final changes = [
    for (final item in _records(player['items']))
      if (_nonzero(item['item_id']) case final int id)
        if (_nonnegative(item['game_time_s']) case final int time)
          ItemChange(
            id: id,
            time: time,
            removed: _nonzero(item['sold_time_s']),
            upgrade: _nonnegative(item['upgrade_id']),
            imbued: _nonzero(item['imbued_ability_id']),
          ),
  ];
  return Participant(
    account: PlayerId.valid(account) ? account : null,
    hero: number(player['hero_id']) ?? 0,
    team: _team(player['team']) ?? -1,
    slot: _nonnegative(player['player_slot']),
    level: _nonzero(player['player_level']),
    entryRank: PlayerRank.fromBadge(
      number(player['player_rank_initial_display_rank']),
    ),
    performance: Performance(
      kills: number(player['kills']),
      deaths: number(player['deaths']),
      assists: number(player['assists']),
      souls: number(player['net_worth']),
    ),
    combat: combatStats(stats),
    taken: number(stats['player_damage_taken']),
    healing: number(stats['player_healing']),
    teamHealing: number(stats['teammate_healing']),
    shielding: number(stats['player_barriering']),
    mitigated: number(stats['damage_mitigated']),
    lastHits: number(player['last_hits']),
    denies: number(player['denies']),
    bulletKills: number(stats['bullet_kills']),
    abilityKills: number(stats['ability_kills']),
    meleeKills: number(stats['melee_kills']),
    items: changes,
    samples: _samples(player),
    defeats: [
      for (final death in _records(player['death_details']))
        if (_nonnegative(death['game_time_s']) case final int time)
          (
            time: time,
            killerSlot: _nonnegative(death['killer_player_slot']),
            duration: _nonzero(death['death_duration_s']),
          ),
    ],
  );
}

TeamValues? _rounds(Object? value) {
  final first = _at(value, 0);
  final second = _at(value, 1);
  if (first == null || second == null) return null;
  return (first: first, second: second);
}

MatchReport _report(Json row) {
  final kind = kindFrom(row['match_mode'], row['game_mode']);
  return MatchReport(
    id: positive(row['match_id']),
    time: matchTime(row['start_time']),
    seconds: _nonnegative(row['duration_s']),
    kind: kind,
    winner: row['not_scored'] == true ? null : _team(row['winning_team']),
    players: _records(row['players']).map(_participant).toList(growable: false),
    rounds: kind == MatchKind.brawl ? _rounds(row['team_score']) : null,
    objectives: [
      for (final target in _records(row['objectives']))
        if (_nonnegative(target['destroyed_time_s']) case final int time
            when time > 1)
          (
            time: time,
            owner: _team(target['team']),
            name: plain(target['team_objective']),
          ),
    ],
    midBosses: [
      for (final boss in _records(row['mid_boss']))
        if (_nonzero(boss['destroyed_time_s']) case final int time)
          (
            time: time,
            killer: _team(boss['team_killed']),
            claimed: _team(boss['team_claimed']),
          ),
    ],
  );
}

List<MatchReport> reportsFrom(Object? data) =>
    rows(data).map(_report).toList(growable: false);
