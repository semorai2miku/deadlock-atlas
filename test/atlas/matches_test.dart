import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/network.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/codec.dart';
import 'package:luma/storage.dart';

import '../support/fake_http.dart';

void main() {
  test('数字好友代码、Steam64、Steam3 和数字主页指向相同玩家', () {
    for (final id in [
      '42',
      ' 42 ',
      '[U:1:42]',
      '76561197960265770',
      'https://steamcommunity.com/profiles/76561197960265770/?l=schinese',
    ]) {
      expect(PlayerId.parse(id), 42);
    }
    expect(PlayerId.steam64(42), 76561197960265770);
    for (final id in [
      '0',
      '4294967296',
      '76561197960265728',
      '-2',
      '+42',
      '1e9',
      'https://elsewhere.test/profiles/76561197960265770',
      'https://steamcommunity.com/id/somebody',
    ]) {
      expect(PlayerId.parse(id), isNull);
    }
    expect(parseMatchId(' 42 '), 42);
    expect(parseMatchId('9999999999999999999'), isNull);
    expect(parseMatchId('3.2'), isNull);
  });

  PlayedGame game(int id, Outcome result) => PlayedGame(
    id: id,
    time: DateTime.utc(2026, 1, id),
    hero: 1,
    outcome: result,
  );

  test('先去重再截取最近 20 场，未计分不往前补', () {
    final list = MatchHistory([
      game(1, Outcome.win),
      game(21, Outcome.unknown),
      for (var i = 2; i <= 21; i++)
        game(
          i,
          i < 13
              ? Outcome.win
              : i < 20
              ? Outcome.loss
              : Outcome.unscored,
        ),
      game(21, Outcome.unknown),
    ]);
    expect(list.games.length, 21);
    expect(list.recent.first.id, 21);
    expect(list.recent.last.id, 2);
    expect(list.scored, 18);
    expect(list.wins, 11);
    expect(list.losses, 7);
    expect(list.percentage, '61.1%');
  });

  test('无结果和确实全负的用户得到不同提示', () {
    expect(MatchHistory([]).winRate, isNull);
    expect(MatchHistory([game(1, Outcome.loss)]).percentage, '0%');
    expect(MatchHistory([game(1, Outcome.win)]).percentage, '100%');
    expect(
      MatchHistory([
        for (final i in [0, 3, 4, 5, 6]) game(i, Outcome.fromCode(i)),
      ]).scored,
      0,
    );
  });

  test('每位英雄的全部收录数据不会被最近 20 场截断', () {
    final history = MatchHistory([
      for (var i = 1; i <= 25; i++)
        game(i, i <= 5 ? Outcome.win : Outcome.loss),
    ]);
    expect(history.recentHeroes.single.value.percentage, '0%');
    expect(history.allHeroes.single.value.percentage, '20%');
    expect(history.allHeroes.single.value.total, 25);
  });
  test('不根据队伍猜胜负，缺失数据不补零', () {
    final h = historyFrom([
      {
        'account_id': 4,
        'match_id': 9,
        'start_time': 1200,
        'player_team': 1,
        'match_result': 1,
        'player_kills': 0,
      },
    ], 4);
    expect(h.percentage, '—');
    expect(h.games.single.performance.kda, '0 / — / —');
    expect(
      () => historyFrom([
        {'account_id': 5},
      ], 4),
      throwsFormatException,
    );
    expect(rankFrom({'rank': 0, 'subrank': 1}).name, '暂无记录');
  });

  test('单局按队伍读取，时间统一为 UTC，明确未计分时不显示胜方', () {
    final match = reportsFrom([
      {
        'match_id': 20,
        'start_time': '2026-03-02 14:25:00',
        'winning_team': 'Team0',
        'not_scored': true,
        'players': [
          {
            'account_id': 0,
            'team': 'Team1',
            'kills': 3,
            'final_stats': {'player_damage': 42},
          },
        ],
      },
    ]).single;
    expect(match.time, DateTime.utc(2026, 3, 2, 14, 25));
    expect(match.players.single.damage, 42);
    expect(match.players.single.account, isNull);
    expect(match.kills(0), isNull);
    expect(match.kills(1), 3);
    expect(match.winner, isNull);
  });

  test('公开缓存先校验再入库，断网保留同一玩家，拒绝访问即移除', () async {
    final db = LumaDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final adapter = ScriptedHttp();
    final http = DioDocumentClient(adapter: adapter);
    addTearDown(http.close);
    final api = DeadlockApi(
      ResourceCache(DriftDocuments(db), GameDocuments(http)),
    );
    final query = api.history(20);
    final data = jsonEncode([
      {
        'match_id': 5,
        'start_time': 333,
        'account_id': 20,
        'player_match_outcome': 1,
      },
    ]);
    adapter.next(
      200,
      body: data,
      headers: {'cache-control': 'public,max-age=300'},
    );
    expect((await query.open().single).value.wins, 1);
    expect((await query.open().single).refreshing, isFalse);
    expect(adapter.requests.length, 1);
    adapter.next(200, body: '[{"account_id":21}]');
    final bad = await query.open(force: true).last;
    expect(bad.value.wins, 1);
    expect(bad.failure?.kind, FailureKind.invalid);
    adapter.next(503, headers: {'retry-after': '0'});
    final failed = await query.open(force: true).toList();
    expect(failed.first.refreshing, isTrue);
    expect(failed.last.failure?.kind, FailureKind.unavailable);
    expect(failed.last.value.wins, 1);
    adapter.next(403);
    await expectLater(
      query.open(force: true).last,
      throwsA(isA<ResourceFailure>()),
    );
    expect(await api.cache.read(query.resource), isNull);
  });
  test('资料仅缓存公开昵称，拒绝不受信任的资源地址', () {
    final data = compactResponse(
      '[{"account_id":42,"personaname":"abc","friends":[1],"realname":"private"}]',
      '/v1/players/steam',
      '42',
    );
    expect(jsonDecode(data), {'name': 'abc'});
    expect(picture('https://other.test/a.webp'), isNull);
    expect(picture('file:///local.webp'), isNull);
    expect(plain('文字<svg>去掉</svg><span>说明</span>'), '文字说明');
  });
  test('常用账号、最近查询和出装副本独立于缓存', () async {
    final db = LumaDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final local = LocalLibrary(DriftPreferences(db));
    var library = const Library().link(1);
    for (var i = 1; i <= 10; i++) {
      library = library.remember(i);
    }
    library = library
        .remember(8)
        .put(
          const SavedGuide(1, 42, '我的出装', '备注', [
            GuideSection('开局', [3, 5], ''),
          ]),
        );
    await local.save(library);
    await DriftDocuments(db).clear();
    final loaded = await local.load();
    expect(loaded.recent, [8, 10, 9, 7, 6, 5, 4, 3]);
    expect(loaded.linkedAccount, 1);
    expect(loaded.find(1, 42)?.sections.first.items, [3, 5]);
    expect(loaded.forget(1).linkedAccount, 1);
    expect(loaded.put(loaded.guides.single, remove: true).guides, isEmpty);
  });
}
