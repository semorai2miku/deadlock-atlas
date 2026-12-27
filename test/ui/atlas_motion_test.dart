import 'dart:ui' show AppExitResponse, PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/desk/sidebar.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/l10n/generated/atlas_strings_zh.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';
import '../support/gallery_host.dart';

void main() {
  final sidebar = find.byKey(const Key('sidebar'));
  final toggle = find.byKey(const Key('sidebar-toggle'));
  final effect = find.byKey(const Key('window-transition'));

  testWidgets('查看更多气泡悬停后切页，动画暂停也不会留在其他页面', (tester) async {
    final prefs = MemoryPreferences();
    await LocalLibrary(prefs).save(const Library(linkedAccount: 42));
    final desk = await openAtlas(tester, preferences: prefs);
    const tip = '查看更多最近对局';
    final button = find.byTooltip(tip);
    final bubble = find.text(tip, findRichText: true, skipOffstage: false);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    final at = tester.getCenter(button);
    await mouse.moveTo(at);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(bubble, findsOneWidget);
    await mouse.moveTo(const Offset(3, 5));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 38));
    expect(bubble, findsOneWidget);
    desk.select(Section.profile);
    await tester.pump();
    expect(desk.section, Section.profile);
    expect(bubble, findsNothing);
    await mouse.moveTo(const Offset(2, 2));
    desk.select(Section.leaderboard);
    await tester.pumpAndSettle();
    expect(bubble, findsNothing);
  });

  testWidgets('侧栏收展有中间帧，图标保持对齐，切页后保留收起状态', (tester) async {
    final preferences = TestAppearanceRepository();
    final desk = await openAtlas(tester, appearance: preferences);
    Map<String, Offset> positions() => {
      for (final item in Section.values)
        item.label(AtlasStringsZh()): tester.getCenter(
          find.byKey(ValueKey('nav-${item.label(AtlasStringsZh())}')),
        ),
      '品牌': tester.getTopLeft(find.byKey(const Key('sidebar-logo'))),
    };
    final before = positions();
    for (final section in Section.values) {
      expect(before[section.label(AtlasStringsZh())]!.dx, 34);
    }
    expect(tester.getSize(sidebar).width, 222);
    await tester.tap(toggle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 72));
    expect(tester.getSize(sidebar).width, inExclusiveRange(68, 222));
    expect(positions(), before);
    await tester.pumpAndSettle();
    expect(tester.getSize(sidebar).width, 68);
    expect(positions(), before);
    for (final item in Section.values) {
      expect(
        find.descendant(
          of: sidebar,
          matching: find.text(item.label(AtlasStringsZh())),
        ),
        findsNothing,
      );
      expect(
        find
            .byKey(ValueKey('nav-${item.label(AtlasStringsZh())}'))
            .hitTestable(),
        findsOneWidget,
      );
    }
    expect(preferences.value.sidebarExpanded, isFalse);
    await tester.tap(find.byTooltip('我的'));
    await tester.pumpAndSettle();
    expect(desk.section, Section.profile);
    expect(tester.getSize(sidebar).width, 68);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(tester.getSize(sidebar).width, 222);
    expect(preferences.value.sidebarExpanded, isTrue);
    expect(positions(), before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('关闭动效后收展立即到位，恢复偏好时不重放动画', (tester) async {
    final repo = TestAppearanceRepository(
      value: const Appearance(sidebarExpanded: false),
    );
    final desk = await openAtlas(tester, appearance: repo);
    expect(tester.getSize(sidebar).width, 68);
    desk.select(Section.settings);
    await tester.pumpAndSettle();
    await tester.tap(find.text('过渡动画'));
    await tester.pumpAndSettle();
    expect(repo.value.animate, isFalse);
    await tester.tap(toggle);
    await tester.pump();
    await tester.pump();
    expect(tester.getSize(sidebar).width, 222);
    expect(tester.widget<FadeTransition>(effect).opacity.value, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('关闭请求先淡出，再把退出权交还给窗口宿主', (tester) async {
    await openAtlas(tester);
    expect(tester.widget<FadeTransition>(effect).opacity.value, 1);
    final exit = tester.binding.handleRequestAppExit();
    await tester.idle();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    expect(
      tester.widget<FadeTransition>(effect).opacity.value,
      inExclusiveRange(0, 1),
    );
    await tester.pumpAndSettle();
    expect(await exit, AppExitResponse.exit);
    expect(tester.widget<FadeTransition>(effect).opacity.value, 0);
  });
}
