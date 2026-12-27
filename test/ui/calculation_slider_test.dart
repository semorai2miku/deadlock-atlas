import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/desk/lesson/calculations.dart';
import 'package:luma/src/desk/lesson/elements.dart';
import 'package:material_ui/material_ui.dart';

/// 从绘制阶段采集实际圆心，避免只检查 onChanged 回调而漏掉视觉延迟。
class _MeasuredThumb extends RoundSliderThumbShape {
  _MeasuredThumb(this.painted);
  final Map<RenderBox, Offset> painted;

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    painted[parentBox] = center;
  }
}

void main() {
  Finder control(int i) => find.byKey(ValueKey('example-$i'));
  String answer(WidgetTester tester) => tester
      .widget<ExampleResult>(find.byKey(const Key('example-result')))
      .value;

  Future<void> open(WidgetTester tester, String id) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Calculation(id, key: ValueKey(id))),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('键盘一次移动一个刻度，快拖松手同步最后的值', (tester) async {
    await open(tester, 'resists');
    final thumb = control(1);
    await tester.tap(thumb, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    double value() => tester.widget<Slider>(thumb).value;
    expect(value(), 40);
    final focus = tester
        .widget<FocusableActionDetector>(
          find.descendant(
            of: thumb,
            matching: find.byType(FocusableActionDetector),
          ),
        )
        .focusNode!;
    focus.requestFocus();
    await tester.pumpAndSettle();
    expect(focus.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(value(), 41);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(value(), 40);

    final origin = tester.getCenter(thumb);
    final gesture = await tester.startGesture(
      origin,
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(150, 0));
    await gesture.moveTo(origin);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(value(), 40);
    expect(answer(tester), '45');
  });

  testWidgets('余额降低时支出和未保全灵魂的上限同步调整', (tester) async {
    await open(tester, 'souls');
    await tester.tapAt(tester.getCenter(control(1)) + const Offset(200, 0));
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getRect(control(0)).centerLeft + const Offset(1, 0),
    );
    await tester.pumpAndSettle();
    for (final i in [1, 2]) {
      final thumb = tester.widget<Slider>(control(i));
      expect(thumb.max, 100);
      expect(thumb.value, 100);
    }
  });

  testWidgets('抗性试算快拖换向时，绘制位置在同一帧跟上鼠标', (tester) async {
    final painted = <RenderBox, Offset>{};
    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.build(brightness: Brightness.dark),
        home: Scaffold(
          body: SliderTheme(
            data: SliderThemeData(thumbShape: _MeasuredThumb(painted)),
            child: const Calculation('resists'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final start = tester.getCenter(control(1));
    final render = painted.keys.singleWhere(
      (r) =>
          (r.localToGlobal(r.size.center(Offset.zero)).dy - start.dy).abs() < 2,
    );
    final gesture = await tester.startGesture(
      start,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    final anchor = painted[render]!.dx;
    var worst = 0.0;
    for (final x in [
      50.0,
      100.0,
      150.0,
      200.0,
      120.0,
      40.0,
      -40.0,
      -120.0,
      -200.0,
      -95.0,
      0.0,
    ]) {
      await gesture.moveTo(start + Offset(x, 0));
      await tester.pump(const Duration(milliseconds: 8));
      final drift = (painted[render]!.dx - anchor - x).abs();
      if (drift > worst) worst = drift;
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(worst, lessThan(2), reason: '快速反向时的最大偏差为 $worst 像素');
    expect(answer(tester), '45');
  });
}
