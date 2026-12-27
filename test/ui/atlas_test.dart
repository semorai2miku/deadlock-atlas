import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';

Future<void> tap(WidgetTester tester, String label) async {
  final target = find.text(label).hitTestable().first;
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  Finder accountInput() => find.descendant(
    of: find.byType(AlertDialog),
    matching: find.byType(TextField),
  );

  testWidgets('只有主动识别并确认后才查询关联账号，临时查看其他玩家不会串号', (tester) async {
    var calls = 0;
    final prefs = MemoryPreferences();
    final feeds = SampleFeeds();
    final desk = await openAtlas(
      tester,
      preferences: prefs,
      sample: feeds,
      detect: () async {
        calls++;
        return 42;
      },
    );
    expect(calls, 0);
    await tap(tester, '我的');
    await tap(tester, '识别本机 Steam');
    expect(calls, 1);
    expect(desk.library.linkedAccount, isNull);
    expect(feeds.paths.where((v) => v.contains('/players/')), isEmpty);
    await tap(tester, '确认关联');
    expect(desk.library.linkedAccount, 42);
    expect(find.text('60%'), findsWidgets);
    expect(find.text('我的战绩'), findsOneWidget);
    expect(desk.current, isNull);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('lookup')), '77');
    await tap(tester, '查询');
    expect(desk.current, 77);
    expect(find.text('好友代码  77'), findsOneWidget);
    expect(desk.library.recent, [77]);
    expect((await LocalLibrary(prefs).load()).linkedAccount, 42);
    await tap(tester, '我的');
    expect(find.text('好友代码  42'), findsOneWidget);
    await tester.tap(find.byTooltip('账号管理'));
    await tester.pumpAndSettle();
    await tap(tester, '解除关联');
    await tap(tester, '解除关联');
    expect((await LocalLibrary(prefs).load()).linkedAccount, isNull);
    expect(desk.current, 77);
    expect(tester.takeException(), isNull);
  });

  testWidgets('识别失败可手动关联，取消不改变本机记录', (tester) async {
    final desk = await openAtlas(tester, detect: () async => null);
    await tap(tester, '我的');
    await tap(tester, '识别本机 Steam');
    expect(find.textContaining('未识别到'), findsOneWidget);
    await tap(tester, '取消');
    expect(desk.library.linkedAccount, isNull);
    await tap(tester, '手动填写 ID');
    await tester.enterText(accountInput(), 'bad');
    await tap(tester, '确认关联');
    expect(find.textContaining('请输入有效'), findsOneWidget);
    await tester.enterText(accountInput(), '76561197960265770');
    await tap(tester, '确认关联');
    expect(desk.library.linkedAccount, 42);
  });

  testWidgets('启动时恢复关联，缓存有效时切页和刷新布局不会再请求', (tester) async {
    final prefs = MemoryPreferences();
    await LocalLibrary(prefs).save(const Library(linkedAccount: 42));
    final feeds = SampleFeeds();
    final desk = await openAtlas(tester, preferences: prefs, sample: feeds);
    desk.select(Section.profile);
    await tester.pumpAndSettle();
    expect(find.text('我的战绩'), findsOneWidget);
    final count = feeds.paths.length;
    desk.select(Section.settings);
    await tester.pumpAndSettle();
    desk.select(Section.profile);
    await tester.pumpAndSettle();
    expect(feeds.paths.length, count, reason: feeds.paths.join(', '));
    feeds.offline = true;
    await tester.tap(find.byTooltip('刷新战绩'));
    await tester.pumpAndSettle();
    expect(find.textContaining('上次同步'), findsOneWidget);
    expect(find.text('60%'), findsOneWidget);
    desk.select(Section.profile);
    await tester.pumpAndSettle();
    expect(find.textContaining('上次同步'), findsOneWidget);
    expect(
      feeds.paths.where((p) => p.endsWith('/match-history')),
      hasLength(2),
    );
    final reads = feeds.paths.length;
    await tester.tap(find.byTooltip('常用英雄'));
    await tester.pumpAndSettle();
    expect(find.text('全部收录 (25)').hitTestable(), findsOneWidget);
    await tap(tester, '全部收录 (25)');
    await tap(tester, '近 20 场');
    expect(find.text('近 20 场').hitTestable(), findsOneWidget);
    expect(feeds.paths.length, reads);
  });

  testWidgets('本机数据只保留一个清除入口，显示用量、清除最近查询并保留角色', (tester) async {
    final prefs = MemoryPreferences();
    final docs = MemoryDocuments();
    await LocalLibrary(prefs)
        .save(const Library(linkedAccount: 42, recent: [77, 88]));
    final desk = await openAtlas(tester, preferences: prefs, documents: docs);
    await tap(tester, '我的');
    final page = find.byKey(const Key('page-input'));
    String currentPage() => tester.widget<TextField>(page).controller!.text;
    await tester.tap(find.byTooltip('下一页'));
    await tester.pumpAndSettle();
    expect(currentPage(), '2');
    await tester.tap(find.byTooltip('账号管理'));
    await tester.pumpAndSettle();
    await tap(tester, '更换账号');
    await tester.enterText(accountInput(), '77');
    await tester.pumpAndSettle();
    expect(currentPage(), '2');
    expect(find.textContaining('将替换当前关联的 42'), findsOneWidget);
    await tap(tester, '确认关联');
    expect(desk.library.linkedAccount, 77);
    expect(currentPage(), '1');
    expect(desk.library.recent, [88]);
    expect(find.text('好友代码  77'), findsOneWidget);
    await tap(tester, '设置');
    await tap(tester, '本地数据');
    expect(find.text('清除最近查询'), findsNothing);
    final usage = find.byKey(const Key('cache-size'));
    expect(
      tester.widget<Text>(usage).data,
      matches(r'^\d+(\.\d+)? (B|KB|MB)$'),
    );
    expect(tester.widget<Text>(usage).data, isNot('0 B'));
    expect(docs.values, isNotEmpty);
    await tap(tester, '清除缓存');
    await tap(tester, '取消');
    expect(desk.library.recent, [88]);
    await tap(tester, '清除缓存');
    await tap(tester, '清除');
    expect(desk.library.recent, isEmpty);
    expect((await LocalLibrary(prefs).load()).recent, isEmpty);
    expect(tester.widget<Text>(usage).data, '0 B');
    expect(docs.values, isEmpty);
    expect(desk.heroes, isEmpty);
    expect((await LocalLibrary(prefs).load()).linkedAccount, 77);
    await tap(tester, '我的');
    expect(desk.heroes, isNotEmpty);
    expect(find.text('好友代码  77'), findsOneWidget);
  });

  testWidgets('昵称提交后选择同名玩家，搜索词与候选隐私字段不入库', (tester) async {
    final feeds = SampleFeeds();
    final docs = MemoryDocuments();
    final desk = await openAtlas(tester, sample: feeds, documents: docs);
    desk.openSearch();
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('lookup')), '同名');
    await tester.pumpAndSettle();
    expect(feeds.paths.where((p) => p.endsWith('/steam-search')), isEmpty);
    await tap(tester, '查询');
    expect(find.text('同名玩家'), findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey('candidate-77')));
    await tester.pumpAndSettle();
    expect(desk.current, 77);
    expect(desk.library.linkedAccount, isNull);
    expect(docs.values.keys.any((k) => k.contains('steam-search')), isFalse);
    expect(docs.values.values.any((v) => v.body.contains('hidden')), isFalse);
    expect(find.text('玩家战绩'), findsOneWidget);
  });

  testWidgets('按比赛号查看双方，点选参赛者进入战绩', (tester) async {
    final desk = await openAtlas(tester);
    await tap(tester, '搜索');
    await tap(tester, '按比赛号查询');
    await tester.enterText(find.byKey(const Key('lookup')), '12345');
    await tap(tester, '查询');
    expect(find.text('对局 #12345'), findsOneWidget);
    expect(find.textContaining('队伍 1'), findsOneWidget);
    await tap(tester, '参赛者42');
    expect(desk.current, isNull);
    expect(find.text('玩家战绩'), findsOneWidget);
    expect(find.text('好友代码  42'), findsOneWidget);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.text('对局 #12345'), findsOneWidget);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.text('12345'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('搜索英雄，进入技能和社区方案，保存独立副本并调整购买顺序', (tester) async {
    final desk = await openAtlas(tester);
    await tap(tester, 'WIKI');
    await tap(tester, '英雄');
    await tester.enterText(find.byType(TextField), 'chiyan');
    await tester.pumpAndSettle();
    expect(find.text('测试英雄'), findsNothing);
    await tap(tester, '炽焱');
    expect(find.text('测试英雄'), findsNothing);
    expect(find.textContaining('测试用的英雄介绍'), findsNothing);
    expect(find.text('角色故事'), findsNothing);
    expect(find.text('初始属性'), findsOneWidget);
    await tap(tester, '主武器');
    expect(find.text('54.5'), findsOneWidget);
    await tap(tester, '主武器');
    expect(find.textContaining('燃烧弹'), findsOneWidget);
    await tap(tester, '查看出装');
    expect(find.text('ID 2772'), findsOneWidget);
    expect(find.textContaining('胜率'), findsNothing);
    expect(find.text('高分局'), findsNothing);
    await tap(tester, '测试方案');
    expect(find.text('技能解锁'), findsOneWidget);
    await tap(tester, '保存到本机');
    expect(desk.library.guides.single.sections.first.items, [2, 3]);
    await tap(tester, '编辑我的副本');
    await tester.tap(find.byTooltip('延后购买').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('guide-note')), '新备注');
    await tap(tester, '保存修改');
    expect(desk.library.guides.single.sections.first.items, [3, 2]);
    expect(desk.library.guides.single.note, '新备注');
    expect(desk.library.guides.single.unlocks, [1]);
    expect(desk.library.guides.single.levels, [1, 1]);
    expect(tester.takeException(), isNull);
  });
}
