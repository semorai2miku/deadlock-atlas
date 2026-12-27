import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/atlas/dashboard.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';
import '../support/gallery_host.dart';

Finder card(HomeBlock block) => find.byKey(ValueKey('enabled-${block.name}'));
Future<void> edit(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('edit-home')));
  await tester.pumpAndSettle();
  expect(find.byType(AlertDialog), findsNothing);
}

void main() {
  final desktop = TargetPlatformVariant.only(TargetPlatform.windows);
  testWidgets('浏览、编辑、保存共用实际卡片和滚动位置，不重新查询', (tester) async {
    final prefs = MemoryPreferences();
    final feeds = SampleFeeds();
    await LocalLibrary(prefs).save(const Library(linkedAccount: 42));
    await openAtlas(
      tester,
      preferences: prefs,
      sample: feeds,
      size: const Size(1180, 556),
    );
    final scroll = tester
        .widget<SingleChildScrollView>(
          find.byKey(const Key('dashboard-scroll')),
        )
        .controller!;
    scroll.jumpTo(206);
    await tester.pumpAndSettle();
    final recent = find.byKey(const ValueKey('home-recent'));
    final element = tester.element(recent);
    final before = tester.getRect(recent);
    final calls = feeds.requests.length;
    final offset = scroll.offset;
    await edit(tester);
    expect(tester.element(recent), same(element));
    expect(tester.getRect(recent), before);
    expect(scroll.offset, offset);
    await tester.tap(find.byTooltip('保存布局'));
    await tester.pumpAndSettle();
    expect(tester.element(recent), same(element));
    expect(tester.getRect(recent), before);
    expect(scroll.offset, offset);
    expect(feeds.requests, hasLength(calls));
  }, variant: desktop);
  testWidgets('直接抓卡片跨列会显示吸附框、其余卡片平滑让位，松开后才提交草稿', (tester) async {
    final prefs = MemoryPreferences();
    final feeds = SampleFeeds();
    await LocalLibrary(prefs).save(const Library(linkedAccount: 42));
    final desk = await openAtlas(tester, preferences: prefs, sample: feeds);
    await edit(tester);
    final left = card(HomeBlock.recent), right = card(HomeBlock.leaders);
    final a = tester.getCenter(left), b = tester.getCenter(right);
    expect(tester.getTopLeft(left).dy, tester.getTopLeft(right).dy);
    final count = feeds.requests.length;
    final drag = await tester.startGesture(a, kind: PointerDeviceKind.mouse);
    await drag.moveBy(const Offset(23, 0));
    await tester.pump();
    await drag.moveTo(b - const Offset(32, 0));
    await tester.pump();
    final slot = find.byKey(const Key('snap-target'));
    expect(slot, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 74));
    expect(tester.getCenter(right).dx, inExclusiveRange(a.dx, b.dx));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.getCenter(slot), Offset(b.dx, a.dy));
    await drag.up();
    await tester.pumpAndSettle();
    expect(slot, findsNothing);
    expect(tester.getCenter(left), Offset(b.dx, a.dy));
    expect(tester.getCenter(right), Offset(a.dx, b.dy));
    expect(desk.library.dashboard.blocks[1], HomeBlock.recent);
    expect(feeds.requests, hasLength(count));
    await tester.tap(find.byTooltip('保存布局'));
    await tester.pumpAndSettle();
    final stored = await LocalLibrary(prefs).load();
    expect(stored.dashboard.blocks[1], HomeBlock.leaders);
    expect(stored.dashboard.blocks[2], HomeBlock.recent);
    expect(tester.takeException(), isNull);
  }, variant: desktop);
  testWidgets('鼠标快速往返并在让位动画中松手，其他组件从当前位置继续移动', (tester) async {
    final prefs = MemoryPreferences();
    final feeds = SampleFeeds();
    await LocalLibrary(prefs).save(const Library(linkedAccount: 42));
    await openAtlas(tester, preferences: prefs, sample: feeds);
    await edit(tester);
    final left = card(HomeBlock.recent), right = card(HomeBlock.leaders);
    final a = tester.getCenter(left), b = tester.getCenter(right);
    final before = feeds.requests.length;
    final sameCard = tester.element(left);
    final mouse = await tester.startGesture(a, kind: PointerDeviceKind.mouse);
    await mouse.moveBy(const Offset(25, 0));
    await tester.pump();
    for (var i = 0; i < 11; i++) {
      final target = i.isEven ? b.dx - 40 : a.dx + 40;
      final current = tester.getCenter(right);
      await mouse.moveTo(Offset(target, a.dy));
      await tester.pump();
      expect(tester.getCenter(right).dx, closeTo(current.dx, 1));
      await tester.pump(const Duration(milliseconds: 38));
      expect(tester.getCenter(left).dx, closeTo(target, 1));
      expect(tester.getCenter(right).dx, inInclusiveRange(a.dx, b.dx));
      expect(tester.element(left), same(sameCard));
    }
    final position = tester.getCenter(right);
    await mouse.up();
    await tester.pump();
    expect(tester.getCenter(right).dx, closeTo(position.dx, 1));
    await tester.pumpAndSettle();
    expect(tester.getCenter(right).dx, closeTo(a.dx, 1));
    expect(tester.getCenter(left).dx, closeTo(b.dx, 1));
    expect(feeds.requests, hasLength(before));
    expect(tester.takeException(), isNull);
  }, variant: desktop);

  testWidgets('窄窗拖到底部自动滚动，取消手势还原位置，退出草稿不改本机记录', (tester) async {
    final desk = await openAtlas(tester, size: const Size(510, 600));
    await edit(tester);
    final top = card(HomeBlock.profile);
    final viewport = tester.getRect(find.byKey(const Key('dashboard-scroll')));
    final initial = tester.getCenter(top);
    final drag = await tester.startGesture(
      initial,
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(0, 30));
    await tester.pump();
    await drag.moveTo(Offset(initial.dx, viewport.bottom - 3));
    await tester.pump();
    final scroll = tester
        .widget<SingleChildScrollView>(
          find.byKey(const Key('dashboard-scroll')),
        )
        .controller!;
    final offset = scroll.offset;
    for (var i = 0; i < 18; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(scroll.offset, greaterThan(offset + 60));
    await drag.cancel();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('snap-target')), findsNothing);
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    expect(tester.getCenter(top), initial);
    await tester.tap(find.byTooltip('移除个人概览'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(desk.library.dashboard.blocks, const Dashboard.defaults().blocks);
    expect(find.byKey(const Key('edit-home')), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: desktop);
  testWidgets('关闭动画后整行组件跨行拖动即时吸附，窗口变化后仍可保存', (tester) async {
    final prefs = TestAppearanceRepository(
      value: const Appearance(animate: false),
    );
    final desk = await openAtlas(tester, appearance: prefs);
    await edit(tester);
    final from = tester.getCenter(card(HomeBlock.profile));
    final target = tester.getCenter(card(HomeBlock.leaders));
    await tester.dragFrom(from, target - from);
    await tester.pump();
    expect(
      tester.getTopLeft(card(HomeBlock.profile)).dy,
      greaterThan(tester.getTopLeft(card(HomeBlock.leaders)).dy),
    );
    tester.view.physicalSize = const Size(360, 410);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('保存布局'));
    await tester.pumpAndSettle();
    expect(desk.library.dashboard.blocks[2], HomeBlock.profile);
    expect(tester.takeException(), isNull);
  }, variant: desktop);
  testWidgets('窄窗打开编辑时支持 Ctrl S，新增的卡片会滚到可见区域', (tester) async {
    final desk = await openAtlas(tester, size: const Size(365, 505));
    await edit(tester);
    await tester.tap(find.byKey(const Key('add-home')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('add-quickSearch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-quickSearch')));
    await tester.pumpAndSettle();
    final box = tester.getRect(find.byKey(const Key('dashboard-scroll')));
    final added = tester.getRect(card(HomeBlock.quickSearch));
    expect(added.bottom, lessThanOrEqualTo(box.bottom));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(desk.library.dashboard.blocks.last, HomeBlock.quickSearch);
    expect(find.byKey(const Key('edit-home')), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: desktop);
}
