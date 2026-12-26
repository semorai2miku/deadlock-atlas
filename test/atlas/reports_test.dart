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
