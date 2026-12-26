import 'package:flutter_test/flutter_test.dart';
import 'package:luma/luma_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../support/gallery_host.dart';

void main() {
  testWidgets('320 宽度下色样仍保持在同一行', (tester) async {
    await openGallery(tester, size: const Size(320, 640));
    final left = tester.getCenter(find.byTooltip('青屿'));
    final right = tester.getCenter(find.byTooltip('琥珀'));
    expect(right.dy, left.dy);
  });

  testWidgets('移动端总览的可点击元素具备文本标签和触控空间', (tester) async {
    await openGallery(tester, size: const Size(412, 915));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('横屏打开软键盘，输入与预览仍可使用', (tester) async {
    await openGallery(tester, size: const Size(844, 390));
    await tester.tap(find.byTooltip('输入控件'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '测试输入');
    tester.view.viewInsets = const FakeViewPadding(bottom: 245);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(find.text('测试输入'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('测试输入'), findsNWidgets(2));
  });

  testWidgets('五种主题色在明暗模式下的正文与按钮文字对比度不低于 4.5', (tester) async {
    await openGallery(tester);
    for (final mode in ['深色', '浅色']) {
      await tester.tap(find.byTooltip(mode));
      await tester.pumpAndSettle();
      for (final swatch in ['青屿', '晴川', '紫藤', '蔷薇', '琥珀']) {
        await tester.tap(find.byTooltip(swatch));
        await tester.pumpAndSettle();
        final context = tester.element(find.byType(LumaShell));
        final colors = context.colors;
        for (final pair in [
          (colors.onSurface, context.luma.panel),
          (colors.onPrimary, colors.primary),
          (colors.primary, context.luma.selection),
        ]) {
          final a = pair.$1.computeLuminance() + .05;
          final b = pair.$2.computeLuminance() + .05;
          expect(
            a > b ? a / b : b / a,
            greaterThanOrEqualTo(4.5),
            reason: '$mode $swatch 文字与背景颜色 $pair',
          );
        }
      }
    }
  });
}
