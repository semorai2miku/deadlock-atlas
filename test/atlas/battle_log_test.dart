import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/codec.dart';

import '../support/sample_feeds.dart';

void main() {
  test('大历史经后台解析后可直达第 108 页，翻页无需再读历史', () async {
    final sample = SampleFeeds()..games = 1105;
    final api = DeadlockApi(
      ResourceCache(MemoryDocuments(), GameDocuments(sample)),
    );
    final history = (await api.history(42).open().last).value;
    final log = BattleLog(history);
    final page = log.page(108);
    expect(page.count, 111);
    expect(page.games.first.id, 100034);
    expect(log.page(111).games, hasLength(5));
    expect(sample.paths, ['/v1/players/42/match-history']);
  });

  test('天梯和匹配按 match_mode 分类，乱斗优先，未知类型不当作匹配', () {
    expect(kindFrom(4, 1), MatchKind.ranked);
    expect(kindFrom(1, 1), MatchKind.casual);
    expect(kindFrom(1, 4), MatchKind.brawl);
    expect(kindFrom(4, 4), MatchKind.brawl);
    expect(kindFrom('Unranked', 'StreetBrawl'), MatchKind.brawl);
    expect(kindFrom('Ranked', 'Normal'), MatchKind.ranked);
    expect(kindFrom(1, 99), MatchKind.other);
    expect(kindFrom(3, 1), MatchKind.bots);
  });

  final sample = MatchHistory([
    for (var i = 1; i <= 47; i++)
      PlayedGame(
        id: i,
        time: DateTime.utc(2026, 9, i),
        hero: i % 2 + 1,
        kind: i.isOdd ? MatchKind.ranked : MatchKind.brawl,
        badge: i.isOdd ? (i % 3 == 0 ? 82 : 83) : null,
        outcome: i < 21
            ? Outcome.win
            : i < 46
            ? Outcome.loss
            : Outcome.unknown,
        performance: const Performance(kills: 4, deaths: 2, assists: 3),
      ),
  ]);

  test('筛选改变概览和近期走势，翻页不改变筛选样本', () {
    expect(sample.overall.total, 47);
    expect(sample.overall.scored, 45);
    expect(sample.overall.percentage, '44.4%');
    expect(sample.percentage, '0%');
    expect(sample.overallKda, 3.5);
    expect(sample.rankedTrend.last, 83);
    final log = BattleLog(
      sample,
      hero: 2,
      mode: MatchKind.ranked,
      outcome: Outcome.win,
    );
    expect(log.games.length, 10);
    expect(log.results.percentage, '100%');
    expect(log.selection.recent, log.games);
    expect(log.selection.overallKda, 3.5);
    expect(log.selection.percentage, '100%');
    expect(BattleLog(sample).selection, same(sample));
    expect(BattleLog(sample, hero: 99).selection.overallKda, isNull);
    expect(log.page(1).games.first.id, 19);
    expect(sample.overall.wins, 20);
    final empty = BattleLog(sample, hero: 1, mode: MatchKind.ranked);
    expect(empty.page(9).games, isEmpty);
    expect(empty.page(9).number, 1);
  });

  test('页码限幅，尾页不补场，改变每页条数也不会漏场', () {
    final log = BattleLog(sample);
    expect(log.page(-1).games.first.id, 47);
    expect(log.page(99).games, hasLength(7));
    expect(log.page(99).number, 5);
    expect(log.page(5, size: 20).count, 3);
    expect(log.page(8, size: 1).links, [1, 0, 7, 8, 9, 0, 47]);
    expect(log.page(47, size: 1).links, [1, 0, 43, 44, 45, 46, 47]);
    expect([for (var i = 1; i <= 5; i++) ...log.page(i).games], sample.games);
    expect(() => log.page(1, size: 0), throwsArgumentError);
  });

  test('段位素材按大段和小段定位，缺失时不伪造分段和百分位', () {
    const rank = PlayerRank(9, 2, null);
    expect(rank.name, '幽虚影 II');
    expect(
      DeadlockApi.rankIcon(rank),
      endsWith('/ranks/9/2/image?format=webp'),
    );
    expect(
      DeadlockApi.rankIcon(const PlayerRank(9, 0, null)),
      endsWith('/rank09_lg.webp'),
    );
    expect(DeadlockApi.rankIcon(const PlayerRank(45, 0, null)), isNull);
    final dist = distributionFrom([
      {'badge': 81, 'players': 810},
      {'badge': 92, 'players': 180},
      {'badge': 93, 'players': 10},
      {'badge': 0, 'players': 30},
    ]);
    expect(dist.below(92), 81);
    expect(dist.below(0), isNull);
    expect(dist.below(91), isNull);
  });

  test('批量统计只保留本人最终数据，伤害为 0 和缺失不同，分母为 0 显示未知', () {
    final raw = jsonEncode([
      {
        'match_id': 500,
        'players': [
          {
            'account_id': 88,
            'final_stats': {'player_damage': 8888},
          },
          {
            'account_id': 42,
            'final_stats': {
              'player_damage': 0,
              'shots_hit': 23,
              'shots_missed': 77,
              'hero_bullets_hit': 50,
              'hero_bullets_hit_crit': 4,
            },
          },
        ],
      },
    ]);
    final body = compactResponse(raw, '/v1/matches/metadata', '42');
    expect(body, isNot(contains('8888')));
    final stats = combatFrom(jsonDecode(body))[500]!;
    expect(stats.accuracy, 23);
    expect(stats.headshots, 8);
    expect(stats.damage, 0);
    expect(stats.objective, isNull);
    expect(const CombatStats(hit: 0, missed: 0).accuracy, isNull);
    expect(const CombatStats(heroHits: 2, criticalHits: 3).headshots, isNull);
  });

  test('头像只允许 Steam 静态站公开中图，不转发任意地址', () {
    final name = '${'a' * 40}_medium.jpg';
    final url = 'https://avatars.steamstatic.com/$name';
    expect(publicAvatar(url), url);
    expect(publicAvatar('$url?other=1'), isNull);
    expect(publicAvatar('https://other.test/$name'), isNull);
    expect(publicAvatar('http://avatars.steamstatic.com/$name'), isNull);
  });
}
