import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/dashboard.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/desk/sidebar.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';

Future<void> _tap(WidgetTester tester, Finder target) async {
  if (target.hitTestable().evaluate().isEmpty)
    await tester.ensureVisible(target.first);
  await tester.pumpAndSettle();
  await tester.tap(target.first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('首页按七个入口排列，修改组件、调整顺序和宽度后保存，取消不覆盖布局', (tester) async {
    final prefs = MemoryPreferences();
    final desk = await openAtlas(tester, preferences: prefs);
    expect(Section.values.take(7).map((s) => s.nameZh), [
      '首页',
      '我的',
      '搜索',
      '数据',
      '图鉴',
      '出装',
      '更新',
    ]);
    expect(desk.section, Section.home);
    await _tap(tester, find.byKey(const Key('edit-home')));
    await _tap(tester, find.byTooltip('移除个人概览'));
    await _tap(tester, find.byTooltip('上移英雄胜率'));
    await _tap(tester, find.byTooltip('英雄胜率占满一行'));
    await _tap(tester, find.byKey(const ValueKey('add-quickSearch')));
    await _tap(tester, find.text('保存布局'));
    final layout = (await LocalLibrary(prefs).load()).dashboard;
    expect(layout.blocks.first, HomeBlock.leaders);
    expect(layout.blocks.last, HomeBlock.quickSearch);
    expect(layout.wide, {HomeBlock.leaders});
    expect(find.byKey(const Key('home-profile')), findsNothing);
    await _tap(tester, find.byKey(const Key('edit-home')));
    await _tap(tester, find.text('恢复默认'));
    await _tap(tester, find.text('取消'));
    expect(desk.library.dashboard.blocks, layout.blocks);
    expect(tester.takeException(), isNull);
  });

  testWidgets('个人概览、最近对局与我的页面共用已有的战绩', (tester) async {
    final prefs = MemoryPreferences();
    await LocalLibrary(prefs).save(const Library(linkedAccount: 42));
    final feeds = SampleFeeds();
    final desk = await openAtlas(tester, preferences: prefs, sample: feeds);
    await _tap(tester, find.byKey(const ValueKey('home-match-100024')));
    expect(find.text('对局 #100024'), findsOneWidget);
    await _tap(tester, find.byTooltip('返回'));
    await _tap(tester, find.byTooltip('打开我的战绩'));
    expect(desk.section, Section.profile);
    expect(
      feeds.paths.where((r) => r.endsWith('/match-history')),
      hasLength(1),
    );
  });

  testWidgets('英雄榜可筛选，切换英雄和天数刷新对应装备，点击打开物品资料', (tester) async {
    final feeds = SampleFeeds();
    final desk = await openAtlas(tester, sample: feeds);
    desk.select(Section.stats);
    await tester.pumpAndSettle();
    final search = find.byKey(const Key('stats-filter'));
    await tester.enterText(search, 'missing');
    await tester.pumpAndSettle();
    expect(find.text('没有符合条件的英雄'), findsOneWidget);
    await tester.enterText(search, 'chiyan');
    await tester.pumpAndSettle();
    expect(find.text('48.0%'), findsOneWidget);
    expect(find.text('平均购买 05:21'), findsOneWidget);
    await _tap(tester, find.text('扩容弹匣'));
    expect(find.text('物品描述'), findsOneWidget);
    Navigator.of(tester.element(find.byType(AlertDialog))).pop();
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const Key('sample-days')));
    await _tap(tester, find.text('近 30 天').hitTestable());
    final equip = feeds.requests
        .where((r) => r.path.endsWith('item-stats'))
        .last;
    expect(equip.queryParameters['hero_ids'], '1');
    final base = feeds.requests
        .where((r) => r.path.endsWith('hero-stats'))
        .last;
    expect(
      equip.queryParameters['min_unix_timestamp'],
      base.queryParameters['min_unix_timestamp'],
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('宽窗切换中文和官方，窄窗从更多页面打开一条更新', (tester) async {
    final desk = await openAtlas(tester);
    desk.select(Section.updates);
    await tester.pumpAndSettle();
    expect(find.textContaining('预览内容'), findsWidgets);
    await _tap(tester, find.text('官方日志'));
    expect(find.textContaining('Sample patch'), findsWidgets);
    await _tap(tester, find.text('查看原文'));
    expect(find.text('无法打开浏览器'), findsOneWidget);
    await _tap(tester, find.text('关闭'));
    tester.view.physicalSize = const Size(450, 610);
    desk.select(Section.home);
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const Key('more-pages')));
    await _tap(tester, find.text('更新').hitTestable());
    expect(find.text('Game Update'), findsOneWidget);
    await _tap(tester, find.text('中文专栏'));
    await _tap(tester, find.text('节日商店与平衡性调整'));
    expect(find.text('更新详情'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
