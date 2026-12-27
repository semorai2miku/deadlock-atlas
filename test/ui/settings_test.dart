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
  testWidgets('切换语言即时更新当前页、导航、系统菜单和弹层，不重建工作区', (tester) async {
    final calls = _windows(tester);
    final prefs = TestAppearanceRepository();
    final desk = await openAtlas(tester, appearance: prefs);
    desk.select(Section.settings);
    await tester.pumpAndSettle();
    await _tap(tester, _key('app-language'));
    await _tap(tester, _key('language-en'));
    expect(prefs.value.language, AppLanguage.en);
    expect(
      calls.lastWhere((call) => call.method == 'language').arguments,
      'en',
    );
    expect(desk.section, Section.settings);
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('Minimize to tray on close'), findsOneWidget);
    expect(find.bySemanticsLabel('Always on top'), findsOneWidget);
    expect(_key('nav-Home'), findsOneWidget);
    await _tap(tester, _key('settings-storage'));
    await _tap(tester, find.text('Clear cache'));
    expect(find.text('Clear cache?'), findsOneWidget);
    await _tap(tester, find.text('Cancel'));
    await _tap(tester, _key('settings-general'));
    await _tap(tester, _key('app-language'));
    await _tap(tester, _key('language-zh'));
    expect(prefs.value.language, AppLanguage.zh);
    expect(find.text('退出时最小化'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('标题栏置顶紧邻最小化，跟随系统实际状态切换，关闭走原生关闭请求', (tester) async {
    final calls = _windows(tester);
    await openAtlas(tester);
    final pin = find.bySemanticsLabel('窗口置顶');
    expect(
      tester.getCenter(find.bySemanticsLabel('最小化')).dx -
          tester.getCenter(pin).dx,
      46,
    );
    await _tap(tester, pin);
    expect(calls.last.method, 'togglePin');
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      _channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('captionChanged', [true, true, false]),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.push_pin_rounded), findsOneWidget);
    expect(find.bySemanticsLabel('取消置顶'), findsOneWidget);
    await _tap(tester, find.bySemanticsLabel('还原'));
    expect(calls.last.method, 'toggleMaximize');
    await _tap(tester, find.bySemanticsLabel('最小化'));
    expect(calls.last.method, 'minimize');
    await _tap(tester, find.bySemanticsLabel('关闭窗口'));
    expect(calls.last.method, 'closeWindow');
  });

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
    expect(find.text('检查更新'), findsOneWidget);
    expect(find.text('GPL-3.0'), findsOneWidget);
    expect(find.text('semorai2miku'), findsOneWidget);
    await _tap(tester, _key('nav-设置'));
    expect(find.text('过渡动画'), findsOneWidget);
    expect(find.text('非官方玩家数据工具，数据来自 Deadlock API。'), findsNothing);
    await _tap(tester, _key('settings-storage'));
    expect(find.text('清除缓存'), findsOneWidget);
    expect(find.text('过渡动画'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('关闭默认驻留托盘，只显示一个开关，保留系统最小化按钮', (tester) async {
    final calls = _windows(tester);
    final prefs = TestAppearanceRepository();
    final desk = await openAtlas(tester, appearance: prefs);
    desk.select(Section.settings);
    await tester.pumpAndSettle();
    final actions = calls
        .where((c) => c.method == 'closeAction')
        .map((c) => c.arguments);
    expect(actions.last, 'tray');
    expect(prefs.value.minimizeOnClose, isTrue);
    expect(find.byIcon(Icons.south_east_rounded), findsOneWidget);
    expect(find.text('最小化到'), findsNothing);
    expect(find.text('退出应用'), findsNothing);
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
    expect(prefs.value.tint, ThemeTint.blue);
    expect(prefs.value.mode, AppearanceMode.dark);
    await _tap(tester, _key('tint-automatic'));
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
    expect(find.text('配色风格'), findsNothing);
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
    expect(prefs.value.tint, ThemeTint.blue);
    expect(prefs.value.customColor, 0xFF13BA80);
    await _tap(tester, _key('tint-custom'));
    expect(prefs.value.tint, ThemeTint.custom);
    expect(tester.takeException(), isNull);
  });

  testWidgets('窄屏和放大字体下可滚动切换配色、托盘开关和本地数据', (tester) async {
    _windows(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final prefs = TestAppearanceRepository(
      value: const Appearance(minimizeOnClose: true),
    );
    final desk = await openAtlas(
      tester,
      appearance: prefs,
      size: const Size(340, 455),
    );
    desk.select(Section.settings);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('退出时最小化'));
    await _tap(tester, _key('settings-appearance'));
    await _tap(tester, _key('tint-green'));
    await _tap(tester, find.byTooltip('自定义颜色'));
    await _tap(tester, find.text('取消'));
    await _tap(tester, _key('settings-storage'));
    await _tap(tester, find.text('清除缓存'));
    await _tap(tester, find.text('取消'));
    expect(prefs.value.tint, ThemeTint.green);
    expect(tester.takeException(), isNull);
  });
}
