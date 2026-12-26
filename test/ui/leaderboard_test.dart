import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/desk/battle_filters.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';

class _Partial extends SampleFeeds {
  final missing = <String>{};
  @override
  Future<DocumentResponse> fetch(
    PublicResource resource, {
    String? etag,
  }) async {
    if (missing.contains(resource.uri.path)) {
      requests.add(resource.uri);
      throw const ResourceFailure(FailureKind.offline);
    }
    return super.fetch(resource, etag: etag);
  }
}

Finder _key(String id) => find.byKey(ValueKey(id));

Future<void> _tap(WidgetTester tester, Finder target) async {
  if (target.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(target.first);
    await tester.pumpAndSettle();
  }
  await tester.tap(target.hitTestable().first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('昵称和 SteamID 搜索保留名次，切换地区后重新排名，赛季之间独立查询', (tester) async {
    final sample = SampleFeeds();
    final desk = await openAtlas(tester, sample: sample);
    await _tap(tester, find.text('排行'));
    expect(desk.section, Section.leaderboard);
    expect(find.text('常用英雄'), findsOneWidget);
    expect(find.text('段位积分'), findsOneWidget);
    expect(find.text('参赛者42'), findsOneWidget);
    expect(find.text('103,470'), findsOneWidget);
    expect(find.text('24 / 7'), findsOneWidget);
    final search = _key('ladder-search');
    final firstRequests = sample.requests.length;
    await tester.enterText(search, '参赛者43');
    await tester.pumpAndSettle();
    expect(_key('ladder-player-42'), findsNothing);
    expect(
      find.descendant(of: _key('ladder-player-43'), matching: find.text('2')),
      findsOneWidget,
    );
    await tester.enterText(search, '${PlayerId.steam64(42)}');
    await tester.pumpAndSettle();
    expect(_key('ladder-player-42'), findsOneWidget);
    expect(_key('ladder-player-43'), findsNothing);
    await _tap(tester, _key('ladder-region'));
    await _tap(tester, _key('ladder-region-northAmerica'));
    expect(find.text('榜内没有匹配的玩家'), findsOneWidget);
    await _tap(tester, find.byTooltip('清空筛选'));
    expect(_key('ladder-player-42'), findsNothing);
    expect(_key('ladder-player-43'), findsOneWidget);
    expect(
      find.descendant(of: _key('ladder-player-43'), matching: find.text('1')),
      findsOneWidget,
    );
    expect(
      sample.paths
          .skip(firstRequests)
          .where(
            (p) => p.endsWith('/scoreboards/players') || p.endsWith('/region'),
          ),
      isEmpty,
    );
    expect(find.text('测试赛季 2'), findsOneWidget);
    await _tap(tester, _key('ladder-period'));
    for (final days in [7, 14, 30]) {
      expect(find.text('近 $days 天'), findsNothing);
    }
    await _tap(tester, find.text('测试赛季 1'));
    final boards = sample.requests.where(
      (uri) => uri.path.endsWith('scoreboards/players'),
    );
    expect(boards, hasLength(2));
    expect(boards.last.queryParameters['max_unix_timestamp'], '1749999999');
    expect(_key('ladder-player-42'), findsNothing);
    expect(find.textContaining('按段位积分排序'), findsNothing);
    expect(find.byTooltip('排行说明'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('英雄榜直达同英雄天梯，对局复盘后逐层返回并保留搜索和关联账号', (tester) async {
    final sample = SampleFeeds();
    final preferences = MemoryPreferences();
    await LocalLibrary(preferences).save(const Library(linkedAccount: 77));
    final desk = await openAtlas(
      tester,
      preferences: preferences,
      sample: sample,
      size: const Size(1340, 980),
    );
    desk.viewPlayer(53);
    await tester.pumpAndSettle();
    desk.select(Section.leaderboard);
    await tester.pumpAndSettle();
    final search = _key('ladder-search');
    final box = tester.getRect(search);
    await _tap(tester, find.text('英雄排行'));
    expect(tester.getRect(search), box);
    expect(_key('ladder-hero'), findsOneWidget);
    await _tap(tester, _key('ladder-hero'));
    await _tap(tester, _key('hero-option-1'));
    expect(desk.rankedHero.value, 1);
    final query = sample.requests.lastWhere(
      (r) => r.path.endsWith('/scoreboards/players'),
    );
    expect(query.queryParameters['hero_id'], '1');
    await tester.enterText(search, '参赛者42');
    await tester.pumpAndSettle();
    expect(find.text('14 / 4'), findsOneWidget);
    await _tap(tester, _key('ladder-player-42'));
    expect(find.text('好友代码  42'), findsOneWidget);
    expect(tester.widget<BattleFilters>(find.byType(BattleFilters)).value, (
      hero: 1,
      mode: MatchKind.ranked,
    ));
    expect(_key('match-100023'), findsNothing);
    await _tap(tester, _key('match-100024'));
    await _tap(tester, _key('report-inspect-0'));
    expect(_key('loadout-slider'), findsOneWidget);
    await _tap(tester, find.byTooltip('返回'));
    expect(find.text('好友代码  42'), findsOneWidget);
    await _tap(tester, find.byTooltip('返回'));
    expect(desk.current, 53);
    expect(desk.library.linkedAccount, 77);
    expect(desk.section, Section.leaderboard);
    expect(tester.widget<TextField>(search).controller!.text, '参赛者42');
    expect(_key('ladder-player-42'), findsOneWidget);
    expect(_key('ladder-player-43'), findsNothing);
    await _tap(tester, find.text('全局段位'));
    expect(_key('ladder-hero'), findsNothing);
    expect(tester.getRect(search), box);
    expect(tester.takeException(), isNull);
  });

  testWidgets('滚动到下方的全局榜玩家，返回保留原位置，切换英雄重置排名', (tester) async {
    final desk = await openAtlas(tester);
    desk.select(Section.leaderboard);
    await tester.pumpAndSettle();
    final list = _key('ladder-list');
    await tester.drag(list, const Offset(0, -635));
    await tester.pumpAndSettle();
    final row = _key('ladder-player-55');
    final before = tester.getTopLeft(row);
    await _tap(tester, row);
    expect(tester.widget<BattleFilters>(find.byType(BattleFilters)).value, (
      hero: null,
      mode: MatchKind.ranked,
    ));
    await _tap(tester, find.byTooltip('返回'));
    expect(tester.getTopLeft(row), before);
    await _tap(tester, find.text('英雄排行'));
    expect(_key('ladder-player-42').hitTestable(), findsOneWidget);
    await _tap(tester, _key('ladder-hero'));
    await _tap(tester, _key('hero-option-2'));
    expect(desk.rankedHero.value, 2);
    await _tap(tester, _key('ladder-player-42'));
    expect(tester.widget<BattleFilters>(find.byType(BattleFilters)).value, (
      hero: 2,
      mode: MatchKind.ranked,
    ));
    await _tap(tester, find.byTooltip('返回'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('从英雄数据中的奖杯直接切入已选英雄排行，复用已加载的数据页', (tester) async {
    final desk = await openAtlas(tester);
    desk.select(Section.stats);
    await tester.pumpAndSettle();
    await tester.enterText(_key('stats-filter'), 'chiyan');
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('查看英雄排行'));
    expect(desk.section, Section.leaderboard);
    expect(desk.rankedHero.value, 1);
    expect(find.text('英雄场次'), findsOneWidget);
    desk.select(Section.stats);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(_key('stats-filter')).controller!.text,
      'chiyan',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('昵称和胜负接口失败时仍能按 ID 打开公开战绩，重试能补回资料', (tester) async {
    final sample = _Partial()
      ..missing.addAll(['/v1/players/hero-stats', '/v1/players/steam']);
    final desk = await openAtlas(tester, sample: sample);
    desk.select(Section.leaderboard);
    await tester.pumpAndSettle();
    expect(find.text('ID 42'), findsOneWidget);
    expect(find.textContaining('胜负统计暂未同步'), findsOneWidget);
    await _tap(tester, _key('ladder-player-42'));
    expect(find.text('好友代码  42'), findsOneWidget);
    await _tap(tester, find.byTooltip('返回'));
    sample.missing.clear();
    await _tap(tester, find.byTooltip('刷新排行'));
    expect(find.text('参赛者42'), findsOneWidget);
    expect(find.text('24 / 7'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('亚洲百人榜与英雄百人榜各自分页，换地区从第一名重新开始', (tester) async {
    final sample = SampleFeeds()..rankedPlayers = 607;
    final desk = await openAtlas(tester, sample: sample);
    desk.select(Section.leaderboard);
    await tester.pumpAndSettle();
    await _tap(tester, _key('ladder-region'));
    await _tap(tester, _key('ladder-region-asia'));
    expect(find.textContaining('亚洲 1–100 名'), findsOneWidget);
    expect(find.text('亚洲'), findsOneWidget);
    expect(find.text('地区未知'), findsNothing);
    expect(_key('ladder-player-42'), findsOneWidget);
    expect(_key('ladder-player-43'), findsNothing);
    await _tap(tester, find.byTooltip('下一页'));
    expect(find.textContaining('亚洲 101–200 名'), findsOneWidget);
    expect(_key('ladder-player-342'), findsOneWidget);
    await _tap(tester, find.text('英雄排行'));
    expect(find.textContaining('亚洲 1–100 名'), findsOneWidget);
    expect(_key('ladder-player-42'), findsOneWidget);
    await _tap(tester, find.byTooltip('下一页'));
    await _tap(tester, _key('ladder-region'));
    await _tap(tester, _key('ladder-region-northAmerica'));
    expect(find.textContaining('北美 1–100 名'), findsOneWidget);
    expect(_key('ladder-player-43'), findsOneWidget);
    expect(
      sample.requests.where((r) => r.path.endsWith('/region')),
      hasLength(7),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('缺少赛季资料时允许重试，不改用近几天的数据', (tester) async {
    final sample = _Partial()..missing.add('/v1/assets/ranked-seasons');
    final desk = await openAtlas(tester, sample: sample);
    desk.select(Section.leaderboard);
    await tester.pumpAndSettle();
    expect(sample.paths.where((s) => s.endsWith('/players')), isEmpty);
    sample.missing.clear();
    await _tap(tester, find.text('重试'));
    expect(find.text('测试赛季 2'), findsOneWidget);
    expect(_key('ladder-player-42'), findsOneWidget);
  });

  testWidgets('跨赛季查询失败可退回当前赛季，旧榜单不冒充新时段', (tester) async {
    final sample = _Partial();
    final desk = await openAtlas(tester, sample: sample);
    desk.select(Section.leaderboard);
    await tester.pumpAndSettle();
    sample.missing.add('/v1/analytics/scoreboards/players');
    await _tap(tester, _key('ladder-period'));
    await _tap(tester, find.text('测试赛季 1'));
    expect(find.textContaining('无法连接数据服务'), findsOneWidget);
    expect(_key('ladder-player-42'), findsNothing);
    await _tap(tester, _key('ladder-period'));
    await _tap(tester, find.text('测试赛季 2'));
    expect(_key('ladder-player-42'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('手动翻页、回车跳页、尾页边界与返回列表都保留全局排名', (tester) async {
    final sample = SampleFeeds()..rankedPlayers = 207;
    final desk = await openAtlas(tester, sample: sample);
    desk.select(Section.leaderboard);
    await tester.pumpAndSettle();
    final boards = sample.requests.where(
      (u) => u.path.endsWith('/scoreboards/players'),
    );
    final batch = sample.requests.where(
      (u) => u.path.endsWith('/players/region'),
    );
    expect(boards, hasLength(1));
    expect(
      batch.single.queryParameters['account_ids']!.split(','),
      hasLength(100),
    );
    expect(_key('ladder-player-42'), findsOneWidget);
    await _tap(tester, find.byTooltip('下一页'));
    expect(boards, hasLength(1));
    expect(find.text('101'), findsOneWidget);
    expect(_key('ladder-player-142'), findsOneWidget);
    await _tap(tester, _key('ladder-player-142'));
    expect(find.text('好友代码  142'), findsOneWidget);
    await _tap(tester, find.byTooltip('返回'));
    expect(_key('ladder-player-142'), findsOneWidget);
    final page = _key('ladder-page-input');
    await tester.enterText(page, '3');
    await tester.pumpAndSettle();
    expect(boards, hasLength(1));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(boards, hasLength(1));
    expect(batch.last.queryParameters['account_ids']!.split(','), hasLength(7));
    expect(_key('ladder-player-242'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is IconButton && w.tooltip == '下一页' && w.onPressed == null,
      ),
      findsOneWidget,
    );
    await tester.enterText(page, '40');
    await _tap(tester, _key('ladder-page-go'));
    expect(find.text('本页没有排名'), findsOneWidget);
    expect(boards.last.queryParameters['start'], '3001');
    await _tap(tester, find.byTooltip('返回第一页'));
    expect(_key('ladder-player-42'), findsOneWidget);
    expect(boards, hasLength(2));
    await _tap(tester, find.byTooltip('下一页'));
    await _tap(tester, find.text('英雄排行'));
    expect(boards.last.queryParameters['start'], isNull);
    expect(_key('ladder-player-42'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
