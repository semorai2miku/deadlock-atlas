import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/loadout.dart';
import 'package:luma/src/atlas/reports.dart';
import 'package:luma/src/deadlock/codec.dart';

import '../support/sample_feeds.dart';

void main() {
  test('技能和装备按图鉴分类，已合成、重新购买、同秒加点和未知资源能区分', () {
    final raw = SampleFeeds().sample(
      Uri.https('api.deadlock-api.com', '/v1/assets/items'),
    );
    final items = itemsFrom(
      jsonDecode(compactResponse(jsonEncode(raw), '/v1/assets/items', null)),
    );
    final result = Loadout(const [
      ItemChange(id: 2, time: 120, removed: 343),
      ItemChange(id: 1, time: 22, upgrade: 0),
      ItemChange(id: 1, time: 120, upgrade: 912354412),
      ItemChange(id: 3, time: 343, upgrade: 1),
      ItemChange(id: 3, time: 352, upgrade: 3),
      ItemChange(id: 2, time: 976),
      ItemChange(id: 99887766, time: 15),
    ], items);
    expect(result.inventory.map((i) => i.id), [3, 2]);
    expect(result.history.map((e) => e.type), [
      ChangeType.other,
      ChangeType.unlock,
      ChangeType.purchase,
      ChangeType.level,
      ChangeType.removed,
      ChangeType.purchase,
      ChangeType.upgrade,
      ChangeType.purchase,
    ]);
  });
  test('按秒回放购买、合成、旧物重购和加点，反向移动不会污染先前状态', () {
    final raw = SampleFeeds().sample(
      Uri.https('api.deadlock-api.com', '/v1/assets/items'),
    );
    final catalog = itemsFrom(
      jsonDecode(compactResponse(jsonEncode(raw), '/v1/assets/items', null)),
    );
    final log = Loadout(const [
      ItemChange(id: 3, time: 50, removed: 78),
      ItemChange(id: 1, time: 0, upgrade: 0),
      ItemChange(id: 2, time: 17, removed: 50),
      ItemChange(id: 1, time: 50, upgrade: 111),
      ItemChange(id: 1, time: 50, upgrade: 222),
      ItemChange(id: 2, time: 70),
      ItemChange(id: 3, time: 78),
      ItemChange(id: 1, time: 90, upgrade: 333),
      ItemChange(id: 999, time: 119),
    ], catalog);
    Iterable<int> items(int time) => log.at(time).inventory.map((e) => e.id);
    expect(log.at(-1), same(LoadoutFrame.empty));
    expect(log.at(0).levels[1], 0);
    expect(items(16), isEmpty);
    expect(items(17), [2]);
    expect(items(49), [2]);
    expect(items(50), [3]);
    expect(log.at(50).levels[1], 2);
    expect(log.at(50), same(log.at(69)));
    expect(items(70), [3, 2]);
    expect(items(78), [2, 3]);
    expect(log.at(90).levels[1], 3);
    expect(log.skills.map((e) => e.time), [0, 50, 50, 90]);
    expect(log.at(150).inventory, log.inventory);
    expect(log.at(1).levels[1], 0);
    expect(items(49), [2]);
    expect(log.history[log.at(50).eventIndex].time, 50);
    expect(log.history[log.at(50).eventIndex + 1].time, 70);
    expect(() => log.at(78).inventory.clear(), throwsUnsupportedError);
    expect(() => log.at(50).levels.clear(), throwsUnsupportedError);
    expect(Loadout([], catalog).at(0), same(LoadoutFrame.empty));
  });

  Map<String, Object?> brawl() => {
    'match_id': 893,
    'start_time': 1720000000,
    'game_mode': 'StreetBrawl',
    'match_mode': 'Unranked',
    'team_score': [1, 3],
    'winning_team': 'Team1',
    'objectives': [
      for (final value in [0, 1, 247])
        {
          'team': 'Team0',
          'team_objective': 'Tier1Lane3',
          'destroyed_time_s': value,
        },
    ],
    'mid_boss': [
      {
        'team_killed': 'Team1',
        'team_claimed': 'Team0',
        'destroyed_time_s': 450,
      },
    ],
    'players': [
      for (var n = 0; n < 8; n++)
        {
          'team': 'Team${n ~/ 4}',
          'hero_id': n + 1,
          'player_slot': n,
          'kills': 3,
          'stats_time_stamp_s': [180, n == 3 ? 419 : 420, 509],
          'stats_net_worth': [n * 100, 5000, 7000],
          'stats_player_damage': [0, 3000, if (n != 1) 5500],
          'items': [
            {'item_id': 2, 'game_time_s': 0, 'sold_time_s': 36},
            {
              'item_id': 4,
              'game_time_s': 36,
              'sold_time_s': 0,
              'upgrade_id': 1,
            },
          ],
          'death_details': [
            {
              'game_time_s': 38,
              'killer_player_slot': 0,
              'death_pos': [1, 2, 3],
            },
          ],
          'final_stats': {'shots_hit': 2, 'shots_missed': 6, 'private': 1},
        },
    ],
  };

  test('乱斗分别展示比分与击杀，零号玩家有效，缓存裁掉坐标与无关字段', () {
    final saved = compactResponse(
      jsonEncode([brawl()]),
      '/v1/matches/metadata',
      null,
    );
    expect(saved, isNot(contains('death_pos')));
    expect(saved, isNot(contains('private')));
    final match = reportsFrom(jsonDecode(saved)).single;
    expect(match.complete, isTrue);
    expect(match.rounds, (first: 1, second: 3));
    expect(match.winner, 1);
    expect(match.kills(1), 12);
    expect(match.objectives.single.time, 247);
    expect(match.midBosses.single.claimed, 0);
    final player = match.players.first;
    expect(match.bySlot(match.players.last.defeats.first.killerSlot), player);
    expect(player.combat.accuracy, 25);
    expect(player.items.first.removed, 36);
    expect(player.items.last.removed, isNull);
  });
  test('对局缓存保留入场段位，未定级、无效、缺失与队伍平均段位互不混用', () {
    final sample = SampleFeeds().sample(
      Uri.https('api.deadlock-api.com', '/v1/matches/metadata', {
        'match_ids': '1024',
      }),
    ) as List;
    final json = jsonDecode(jsonEncode(sample)) as List;
    final players = json.single['players'] as List;
    players[1]['player_rank_initial_display_rank'] = 0;
    players[2]['player_rank_initial_display_rank'] = 97;
    players[3].remove('player_rank_initial_display_rank');
    players[3]['average_badge'] = 116;
    final cache = compactResponse(
      jsonEncode(json),
      '/v1/matches/metadata',
      null,
    );
    final match = reportsFrom(jsonDecode(cache)).single;
    expect(match.players.first.entryRank?.badge, 92);
    expect(match.players[1].entryRank?.tier, 0);
    expect(match.players[2].entryRank, isNull);
    expect(match.players[3].entryRank, isNull);
    expect(cache, isNot(contains('average_badge')));
  });
  test('批量段位按账号匹配，未请求的账号、额外字段和无效段位不显示', () {
    final cache = compactResponse(
      jsonEncode([
        {'account_id': 44, 'badge': 0},
        {
          'account_id': 42,
          'badge': 115,
          'last_match': {'match_id': 812},
        },
        {'account_id': 41, 'badge': 11},
        {'account_id': 45, 'badge': 19},
      ]),
      '/v1/players/rank',
      '42,43,44,45',
    );
    final ranks = participantRanksFrom(jsonDecode(cache));
    expect(ranks.keys, unorderedEquals([42, 44]));
    expect(ranks[42]?.badge, 115);
    expect(ranks[44]?.tier, 0);
    expect(cache, isNot(contains('last_match')));
    expect(cache, isNot(contains('41')));
  });
  test('按真实时刻合并双方采样，缺值不补零，两个指标独立', () {
    final match = reportsFrom([brawl()]).single;
    final economy = match.trend(TrendMetric.economy);
    expect(economy.map((v) => v.time), [180, 509]);
    expect(economy.first.values, (first: 600, second: 2200));
    expect(match.trend(TrendMetric.damage).single, (
      time: 180,
      values: (first: 0, second: 0),
    ));
  });
  test('缺人时不生成可比较的趋势，常规模式不展示回合数', () {
    final match = reportsFrom([
      {...brawl(), 'game_mode': 'Normal'},
    ]).single;
    expect(match.complete, isFalse);
    expect(match.rounds, isNull);
    expect(match.trend(TrendMetric.economy), isEmpty);
    expect(match.kills(1), isNull);
  });
}
