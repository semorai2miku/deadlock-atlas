import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/desk/sidebar.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';
import '../support/gallery_host.dart';

const _channel = MethodChannel('dev.semorai.luma/desktop');

List<MethodCall> _windows(WidgetTester tester) {
  final calls = <MethodCall>[];
  debugDefaultTargetPlatformOverride = TargetPlatform.windows;
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_channel, (call) async {
    calls.add(call);
    return call.method == 'accent' ? 0xFF8833CC : null;
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(_channel, null);
    debugDefaultTargetPlatformOverride = null;
  });
  return calls;
}

Future<void> _accent(WidgetTester tester, int color) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    _channel.name,
    const StandardMethodCodec().encodeMethodCall(
      MethodCall('accentChanged', color),
    ),
    (_) {},
  );
  await tester.pumpAndSettle();
}

Finder _key(String value) => find.byKey(ValueKey(value));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
  }
  await tester.tap(finder.hitTestable().first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('关于在设置下方，独立显示图标、版本和一句说明，侧栏不再切换主题', (tester) async {
    _windows(tester);
    final desk = await openAtlas(tester);
    final sidebar = find.byType(AtlasSidebar);
    expect(
      tester.getCenter(_key('nav-关于')).dy,
      greaterThan(tester.getCenter(_key('nav-设置')).dy),
    );
    for (final title in ['浅色', '深色']) {
      expect(
        find.descendant(of: sidebar, matching: find.text(title)),
        findsNothing,
      );
      expect(find.byTooltip(title), findsNothing);
    }
    await _tap(tester, _key('nav-关于'));
    expect(desk.section, Section.about);
    expect(find.text('异锁图鉴'), findsOneWidget);
    expect(find.text('Deadlock Atlas'), findsOneWidget);
    expect(_key('about-version'), findsOneWidget);
    expect(find.text('非官方玩家数据工具，数据来自 Deadlock API。'), findsOneWidget);
    expect(find.textContaining('检查更新'), findsNothing);
    await _tap(tester, _key('nav-设置'));
    expect(find.text('过渡动画'), findsOneWidget);
    expect(find.text('非官方玩家数据工具，数据来自 Deadlock API。'), findsNothing);
    await _tap(tester, _key('settings-storage'));
    expect(find.text('清理缓存'), findsOneWidget);
    expect(find.text('过渡动画'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('关闭行为默认退出，切换任务栏和托盘后仍有明确退出入口', (tester) async {
    final calls = _windows(tester);
    final prefs = TestAppearanceRepository();
    final desk = await openAtlas(tester, appearance: prefs);
    desk.select(Section.settings);
    await tester.pumpAndSettle();
    final actions = calls
        .where((c) => c.method == 'closeAction')
        .map((c) => c.arguments);
    expect(actions.last, 'exit');
    expect(_key('minimize-target'), findsNothing);
    await _tap(tester, find.text('退出时最小化'));
    expect(actions.last, 'taskbar');
    await _tap(tester, _key('minimize-target'));
    await _tap(tester, _key('minimize-tray'));
    expect(actions.last, 'tray');
    expect(prefs.value.minimizeTarget, MinimizeTarget.tray);
    await _tap(tester, find.text('退出应用'));
    expect(calls.last.method, 'quit');
    await _tap(tester, find.text('退出时最小化'));
    expect(actions.last, 'exit');
    expect(_key('minimize-target'), findsNothing);
    await _tap(tester, find.text('退出时最小化'));
    expect(actions.last, 'tray');
    expect(tester.takeException(), isNull);
  });

  testWidgets('自动主题色接收系统变化，固定色忽略系统变化，自定义颜色只在应用后保存', (tester) async {
    _windows(tester);
    final prefs = TestAppearanceRepository();
    final desk = await openAtlas(tester, appearance: prefs);
    desk.select(Section.settings);
    await tester.pumpAndSettle();
    await _tap(tester, _key('settings-appearance'));
    Color primary() =>
        Theme.of(tester.element(_key('theme-mode'))).colorScheme.primary;
    final purple = primary();
    await _accent(tester, 0xFF269A27);
    expect(primary(), isNot(purple));
    await _tap(tester, _key('tint-red'));
    final red = primary();
    expect(prefs.value.tint, ThemeTint.red);
    await _accent(tester, 0xFF1750EB);
    expect(primary(), red);
    await _tap(tester, _key('theme-mode'));
    await _tap(tester, _key('theme-mode-dark'));
    expect(prefs.value.mode, AppearanceMode.dark);
    await _tap(tester, _key('theme-style'));
    await _tap(tester, _key('theme-style-soft'));
    expect(prefs.value.paletteStyle, PaletteStyle.soft);
    await _tap(tester, find.byTooltip('自定义颜色'));
    await tester.enterText(_key('color-hex'), '12');
    await tester.pumpAndSettle();
    expect(find.textContaining('请输入六位'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '应用'))
          .onPressed,
      isNull,
    );
    await _tap(tester, find.text('取消'));
    expect(prefs.value.tint, ThemeTint.red);
    await _tap(tester, find.byTooltip('自定义颜色'));
    await tester.enterText(_key('color-hex'), '#13bA80');
    await _tap(tester, find.text('应用'));
    expect(prefs.value.tint, ThemeTint.custom);
    expect(prefs.value.customColor, 0xFF13BA80);
    await _tap(tester, find.byTooltip('重置主题色彩'));
    expect(prefs.value.mode, AppearanceMode.dark);
    expect(prefs.value.paletteStyle, PaletteStyle.vivid);
    expect(prefs.value.tint, ThemeTint.automatic);
    expect(prefs.value.customColor, 0xFF13BA80);
    await _tap(tester, _key('tint-custom'));
    expect(prefs.value.tint, ThemeTint.custom);
    expect(tester.takeException(), isNull);
  });

  testWidgets('窄屏和放大字体下可滚动切换配色、最小化目标和本地数据', (tester) async {
    _windows(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final prefs = TestAppearanceRepository(
      value: const Appearance(
        minimizeOnClose: true,
        minimizeTarget: MinimizeTarget.tray,
      ),
    );
    final desk = await openAtlas(
      tester,
      appearance: prefs,
      size: const Size(340, 455),
    );
    desk.select(Section.settings);
    await tester.pumpAndSettle();
    await _tap(tester, _key('minimize-target'));
    await _tap(tester, _key('minimize-taskbar'));
    await _tap(tester, _key('settings-appearance'));
    await _tap(tester, _key('tint-green'));
    await _tap(tester, find.byTooltip('自定义颜色'));
    await _tap(tester, find.text('取消'));
    await _tap(tester, _key('settings-storage'));
    await _tap(tester, find.text('清理缓存'));
    await _tap(tester, find.text('取消'));
    expect(prefs.value.tint, ThemeTint.green);
    expect(tester.takeException(), isNull);
  });
}
