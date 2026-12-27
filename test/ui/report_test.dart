import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/desk/home_page.dart';
import 'package:luma/src/desk/rank_icon.dart';
import 'package:luma/src/desk/report_page.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';

Future<void> _tap(WidgetTester tester, Finder target) async {
  if (target.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(target.first);
    await tester.pumpAndSettle();
  }
  await tester.tap(target.hitTestable().first);
  await tester.pumpAndSettle();
}

class _CasualFeeds extends SampleFeeds {
  _CasualFeeds({required this.brawl});
  final bool brawl;

  @override
  Object sample(Uri uri) {
    if (uri.path == '/v1/players/rank') {
      return [
        {'account_id': 44, 'badge': 0},
        {'account_id': 42, 'badge': 115},
      ];
    }
    final input = super.sample(uri);
    if (uri.path != '/v1/matches/metadata' || input is! List) return input;
    return [
      for (final match in input.cast<Map<String, Object?>>())
        {
          ...match,
          'match_mode': 'Unranked',
          'game_mode': brawl ? 'StreetBrawl' : 'Normal',
          'players': [
            for (final player
                in (match['players']! as List).cast<Map<String, Object?>>())
              {...player}..remove('player_rank_initial_display_rank'),
          ],
        },
    ];
  }
}

void main() {
  testWidgets('左侧拖动逐级返回，短拖和正文拖动不离开，查询页也支持侧键', (tester) async {
    final desk = await openAtlas(tester);
    desk.viewPlayer(42);
    await tester.pumpAndSettle();
    openReport(tester.element(find.text('玩家战绩')), 12345);
    await tester.pumpAndSettle();

    Future<void> drag(Offset start, double dx) async {
      final mouse = await tester.startGesture(
        start,
        kind: PointerDeviceKind.mouse,
      );
      await mouse.moveBy(Offset(dx, 0));
      await tester.pump(const Duration(milliseconds: 200));
      await mouse.up();
      await mouse.removePointer();
      await tester.pumpAndSettle();
    }

    await drag(const Offset(12, 346), 24);
    await drag(const Offset(465, 305), 330);
    expect(find.text('对局 #12345'), findsOneWidget);
    await drag(const Offset(12, 346), 168);
    expect(find.text('对局 #12345'), findsNothing);
    expect(find.text('玩家战绩'), findsOneWidget);
    final button = await tester.startGesture(
      tester.getCenter(find.text('玩家战绩')),
      kind: PointerDeviceKind.mouse,
      buttons: kBackMouseButton,
    );
    await button.up();
    await button.removePointer();
    await tester.pumpAndSettle();
    expect(find.text('战绩查询'), findsOneWidget);
    expect(desk.current, isNull);
    expect(tester.takeException(), isNull);
  });
  testWidgets('天梯两队第二列为入场徽章，点徽章进入本局详情，不额外查询段位', (tester) async {
    final sample = SampleFeeds();
    await openAtlas(tester, sample: sample, size: const Size(1340, 980));
    openReport(tester.element(find.byType(HomePage)), 12345);
    await tester.pumpAndSettle();
    expect(find.text('段位'), findsNWidgets(2));
    expect(find.byType(RankIcon), findsNWidgets(12));
    expect(sample.paths, isNot(contains('/v1/players/rank')));
    final first = find.byKey(const ValueKey('report-rank-0'));
    final last = find.byKey(const ValueKey('report-rank-11'));
    final x = tester.getCenter(first).dx;
    expect(x, tester.getCenter(last).dx);
    expect(x, tester.getCenter(find.text('段位').first).dx);
    expect(x, greaterThan(tester.getTopRight(find.text('参赛者42')).dx));
    expect(x, lessThan(tester.getTopLeft(find.text('K / D / A').first).dx));
    expect(find.byTooltip('入场段位 · 幽虚影 II'), findsNWidgets(2));
    await _tap(tester, first);
    expect(find.text('玩家战绩'), findsOneWidget);
    expect(find.text('参赛者42'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final brawl in [false, true]) {
    testWidgets('${brawl ? "乱斗" : "匹配"}缺少入场段位时批量补齐，隐藏账号保持占位', (tester) async {
      final sample = _CasualFeeds(brawl: brawl);
      await openAtlas(tester, sample: sample, size: const Size(1250, 950));
      openReport(tester.element(find.byType(HomePage)), 12345);
      await tester.pumpAndSettle();
      final calls = sample.requests.where((r) => r.path == '/v1/players/rank');
      expect(
        calls.single.queryParameters['account_ids']!.split(','),
        hasLength(12),
      );
      expect(find.byTooltip('近期天梯 · 不朽之星 V'), findsOneWidget);
      expect(find.byTooltip('近期天梯 · 未定级'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('report-rank-0')),
          matching: find.byTooltip('近期天梯 · 不朽之星 V'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('report-rank-1')),
          matching: find.text('—'),
        ),
        findsOneWidget,
      );
      await _tap(tester, find.text('经济与伤害'));
      await _tap(tester, find.text('战绩总览'));
      expect(calls, hasLength(1));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('对局分栏共用数据，装备、趋势、击杀与玩家跳转不覆盖当前关联', (tester) async {
    final prefs = MemoryPreferences();
    await LocalLibrary(prefs).save(const Library(linkedAccount: 42));
    final sample = SampleFeeds();
    final desk = await openAtlas(
      tester,
      preferences: prefs,
      sample: sample,
      size: const Size(1300, 950),
    );
    desk.select(Section.profile);
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const ValueKey('match-100024')));
    expect(find.text('对局 #100024'), findsOneWidget);
    expect(find.text('参赛者42'), findsOneWidget);
    expect(find.text('参赛者53'), findsOneWidget);
    expect(find.text('目标伤害'), findsNWidgets(2));
    final requests = sample.requests.where(
      (e) =>
          e.path.endsWith('/steam') &&
          e.queryParameters['account_ids']!.contains(','),
    );
    expect(requests, hasLength(1));
    expect(
      requests.single.queryParameters['account_ids']!.split(','),
      hasLength(12),
    );
    await _tap(tester, find.byKey(const ValueKey('report-inspect-1')));
    expect(find.text('参赛者43'), findsOneWidget);
    expect(find.byKey(const ValueKey('inventory-2')), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('inventory-3')));
    expect(find.text('物品描述'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('close-item')));
    await _tap(tester, find.text('只看技能'));
    Finder log(String text) => find.descendant(
      of: find.byKey(const Key('purchase-log')),
      matching: find.text(text),
    );
    expect(log('燃烧弹'), findsNWidgets(2));
    expect(log('扩容弹匣'), findsNothing);
    await _tap(tester, find.text('只看装备'));
    expect(log('移除'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('pick-player-0')));
    expect(find.text('参赛者42'), findsOneWidget);
    await _tap(tester, find.text('经济与伤害'));
    expect(
      tester.widget<Text>(find.byKey(const Key('trend-index'))).data,
      endsWith(' / 8'),
    );
    await _tap(tester, find.byTooltip('上个采样'));
    expect(find.text('25:00'), findsOneWidget);
    await _tap(tester, find.text('玩家伤害').first);
    final plot = find.byKey(const Key('team-trend'));
    await tester.tapAt(tester.getTopLeft(plot) + const Offset(4, 40));
    await tester.pumpAndSettle();
    expect(find.text('03:00'), findsNWidgets(2));
    await _tap(tester, find.text('时间线'));
    await _tap(tester, find.text('地图目标'));
    expect(find.text('击败中立首领'), findsOneWidget);
    expect(find.text('队伍 2获得奖励'), findsOneWidget);
    await _tap(tester, find.text('只看炽焱'));
    expect(find.text('击败中立首领'), findsNothing);
    await _tap(tester, find.text('战绩总览'));
    expect(
      sample.requests.where(
        (r) => r.queryParameters['include_player_items'] == 'true',
      ),
      hasLength(1),
    );
    expect(requests, hasLength(1));
    await _tap(tester, find.text('参赛者43'));
    expect(find.text('好友代码  43'), findsOneWidget);
    expect(desk.current, isNull);
    expect(desk.section, Section.profile);
    expect(find.byTooltip('返回查询'), findsNothing);
    await _tap(tester, find.byTooltip('返回'));
    expect(find.text('对局 #100024'), findsOneWidget);
    expect(find.text('参赛者43'), findsOneWidget);
    await _tap(tester, find.byTooltip('返回'));
    expect(find.text('好友代码  42'), findsOneWidget);
    expect(requests, hasLength(1));
    expect(desk.library.linkedAccount, 42);
    expect(tester.takeException(), isNull);
  });

  testWidgets('点击数值打开个人明细，从明细进入玩家战绩再返回，保留对局和原搜索状态', (tester) async {
    final sample = SampleFeeds();
    final desk = await openAtlas(
      tester,
      sample: sample,
      size: const Size(1300, 950),
    );
    desk.viewPlayer(77);
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const Key('match-100024')));
    final row = find.byKey(const ValueKey('report-inspect-1'));
    final value = find.descendant(of: row, matching: find.byType(Text)).first;
    await _tap(tester, value);
    expect(find.text('参赛者43'), findsOneWidget);
    expect(find.text('玩家战绩'), findsOneWidget);
    await _tap(tester, find.text('玩家战绩'));
    expect(find.text('好友代码  43'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('match-100023')));
    expect(find.text('对局 #100023'), findsOneWidget);
    await _tap(tester, find.byTooltip('返回'));
    expect(find.text('好友代码  43'), findsOneWidget);
    await _tap(tester, find.byTooltip('返回'));
    expect(find.text('对局 #100024'), findsOneWidget);
    expect(find.text('参赛者43'), findsOneWidget);
    expect(find.text('玩家战绩'), findsOneWidget);
    await _tap(tester, find.byTooltip('返回'));
    expect(find.text('好友代码  77'), findsOneWidget);
    expect(desk.current, 77);
    expect(desk.library.recent, [77]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('拖动回放、点加点和相邻事件，切换玩家与返回后保留时刻', (tester) async {
    final feeds = SampleFeeds();
    await openAtlas(tester, sample: feeds, size: const Size(1340, 980));
    openReport(tester.element(find.byType(HomePage)), 12345, account: 42);
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const ValueKey('report-inspect-0')));
    final slider = find.byKey(const Key('loadout-slider'));
    final first = find.byKey(const ValueKey('inventory-2'));
    final later = find.byKey(const ValueKey('inventory-3'));
    String? level() => tester
        .widget<Text>(find.byKey(const ValueKey('skill-progress-1')))
        .data;
    int second() => tester.widget<Slider>(slider).value.round();
    expect(second(), 1694);
    expect(first, findsNothing);
    expect(later, findsOneWidget);
    expect(level(), '+1');
    final requests = feeds.requests.length;
    final gesture = await tester.startGesture(tester.getCenter(slider));
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      final fraction = i.isEven ? 0.7 : 0.1;
      await gesture.moveTo(
        tester.getTopLeft(slider) +
            Offset(tester.getSize(slider).width * fraction, 12),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(second(), inInclusiveRange(94, 186));
    expect(first, findsOneWidget);
    expect(later, findsNothing);
    expect(level(), '解锁');
    await _tap(tester, find.byKey(const ValueKey('skill-step-1')));
    expect(second(), 187);
    expect(level(), '+1');
    await _tap(tester, find.byTooltip('下个变动'));
    expect(second(), 536);
    expect(first, findsNothing);
    expect(later, findsOneWidget);
    await _tap(tester, find.byTooltip('上个变动'));
    expect(second(), 187);
    await _tap(tester, find.byKey(const ValueKey('change--1')));
    expect(second(), 94);
    expect(feeds.requests.length, requests);
    await _tap(tester, find.byKey(const ValueKey('pick-player-1')));
    expect(second(), 94);
    await _tap(tester, find.text('玩家战绩'));
    await _tap(tester, find.byTooltip('返回'));
    expect(second(), 94);
    expect(first, findsOneWidget);
    await _tap(tester, find.text('战绩总览'));
    await _tap(tester, find.text('装备与技能'));
    expect(second(), 94);
    expect(find.text('参赛者43'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in [
    const Size(340, 360),
    const Size(690, 510),
    const Size(860, 720),
  ]) {
    testWidgets('对局分栏与弹性表格适应 $size', (tester) async {
      if (size.width > 600) {
        tester.platformDispatcher.textScaleFactorTestValue = 1.4;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      }
      await openAtlas(tester, size: size);
      openReport(tester.element(find.byType(HomePage)), 12345, account: 44);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final title in ['装备与技能', '时间线', '经济与伤害', '战绩总览']) {
        await _tap(tester, find.text(title));
        expect(tester.takeException(), isNull, reason: title);
      }
    });
  }
}
