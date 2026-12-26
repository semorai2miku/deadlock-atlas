import 'package:flutter_test/flutter_test.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:material_ui/material_ui.dart';

import '../support/gallery_host.dart';

void main() {
  testWidgets('重试演示经历加载和空内容，手动选择会取消上次计时', (tester) async {
    await openGallery(tester);
    await tester.tap(find.byIcon(Icons.forum_outlined));
    await tester.pumpAndSettle();
    expect(find.text('暂无内容'), findsOneWidget);
    await tester.tap(find.text('失败'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(find.text('正在加载'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('暂无内容'), findsOneWidget);

    await tester.tap(find.text('失败'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.tap(find.text('失败'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('加载失败'), findsOneWidget);
  });

  testWidgets('桌面导航改为手机底栏后保留输入和选择', (tester) async {
    await openGallery(tester);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.text('输入控件'));
    await tester.pumpAndSettle();
    const field = ValueKey('preview-input');
    await tester.enterText(find.byKey(field), '可复用');
    await tester.pump();
    expect(find.text('可复用'), findsNWidgets(2));

    tester.view.physicalSize = const Size(820, 540);
    await tester.pumpAndSettle();
    expect(find.byTooltip('组件总览'), findsOneWidget);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await tester.tap(find.text('反馈'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byKey(field), findsNothing);
    await tester.tap(find.text('控件'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(field)).controller!.text, '可复用');
    await tester.tap(find.byTooltip('清空输入'));
    await tester.pumpAndSettle();
    expect(find.text('可复用'), findsNothing);
  });

  testWidgets('调色带、明暗和密度同步到控件与存储', (tester) async {
    final store = await openGallery(tester);
    await tester.tap(find.byTooltip('紫藤'));
    await tester.pumpAndSettle();
    expect(find.text('#7857BD'), findsOneWidget);
    expect(store.value.accent, Accent.violet);
    await tester.tap(find.byTooltip('深色'));
    await tester.pumpAndSettle();
    final shell = tester.element(find.byType(LumaShell));
    expect(shell.colors.brightness, Brightness.dark);
    final spacing = shell.luma.gap;
    await tester.tap(find.text('紧凑布局'));
    await tester.pumpAndSettle();
    expect(shell.luma.gap, lessThan(spacing));
    expect(store.value.compact, isTrue);
    await tester.tap(find.text('过渡动效'));
    await tester.pumpAndSettle();
    expect(shell.reduceMotion, isTrue);
    expect(store.saves, 4);

    await tester.tap(find.text('外观设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('恢复默认外观'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('恢复默认'));
    await tester.pumpAndSettle();
    expect(store.value.accent, Accent.jade);
    expect(store.value.mode, AppearanceMode.system);
    expect(store.value.compact, isFalse);
    expect(store.value.animate, isTrue);
  });

  for (final size in [const Size(390, 844), const Size(1180, 800)]) {
    testWidgets('自适应面板返回选中内容，宽度 ${size.width}', (tester) async {
      await openGallery(tester, size: size);
      final narrow = size.width < 680;
      await tester.tap(find.text(narrow ? '反馈' : '交互反馈').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('自适应面板'));
      await tester.pumpAndSettle();
      expect(
        find.byType(narrow ? DraggableScrollableSheet : Dialog),
        findsOneWidget,
      );
      await tester.tap(find.text('提醒'));
      await tester.pumpAndSettle();
      expect(find.text('已选择「提醒」'), findsOneWidget);
    });
  }

  testWidgets('小窗口与大字号下全部页面可以切换与滚动', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openGallery(tester, size: const Size(320, 640));
    expect(find.byTooltip('明暗模式'), findsOneWidget);
    for (final title in ['控件', '反馈', '外观', '总览']) {
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -830),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('读取失败后的重试重新加载原设置，不写入默认外观', (tester) async {
    final repository = TestAppearanceRepository(
      value: const Appearance(accent: Accent.amber),
    )..fails = true;
    await openGallery(tester, repository: repository);
    expect(find.textContaining('无法读取外观'), findsOneWidget);
    repository.fails = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(repository.saves, 0);
    expect(find.text('琥珀'), findsOneWidget);
  });

  testWidgets('无法读写时保留本次外观，可在存储恢复后重试', (tester) async {
    final repository = TestAppearanceRepository()..fails = true;
    await openGallery(tester, repository: repository);
    expect(find.textContaining('无法读取外观'), findsOneWidget);
    await tester.tap(find.byTooltip('晴川'));
    await tester.pumpAndSettle();
    expect(find.text('晴川'), findsOneWidget);
    expect(find.textContaining('无法保存外观'), findsOneWidget);
    expect(repository.saves, 0);
    repository.fails = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(repository.value.accent, Accent.blue);
    expect(find.textContaining('无法保存外观'), findsNothing);
  });
}
