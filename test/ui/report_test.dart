import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/desk/home_page.dart';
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

void main() {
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
    expect(find.text('燃烧弹'), findsNWidgets(2));
    expect(find.text('扩容弹匣'), findsNothing);
    await _tap(tester, find.text('只看装备'));
    expect(find.text('移除'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('pick-player-0')));
    expect(find.text('参赛者42'), findsOneWidget);
    await _tap(tester, find.text('经济与伤害'));
    expect(find.textContaining('8 个采样点'), findsOneWidget);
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
