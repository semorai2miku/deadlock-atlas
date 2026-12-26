import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';
import '../support/gallery_host.dart';

void main() {
  testWidgets('客户区缩放按物理像素换算，松开时恢复，战绩和筛选状态不丢失', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final feeds = SampleFeeds();
    const channel = OptionalMethodChannel('dev.semorai.luma/viewport');
    final messenger = tester.binding.defaultBinaryMessenger;
    final registrations = <Object?>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      registrations.add(call.arguments);
      return null;
    });
    final desk = await openAtlas(tester, sample: feeds);
    desk.viewPlayer(42);
    await tester.pumpAndSettle();
    expect(registrations, [true]);
    await tester.tap(find.byTooltip('下一页'));
    await tester.pumpAndSettle();
    final view = find.byType(Scaffold).first;
    final count = feeds.paths.where((s) => s.endsWith('/match-history')).length;
    tester.view.physicalSize = const Size(1770, 1200);
    tester.view.devicePixelRatio = 1.5;
    await tester.pumpAndSettle();

    Future<void> send(List<int>? size) async {
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall('size', size)),
        (_) {},
      );
      await tester.pumpAndSettle();
    }

    await send([1515, 975]);
    expect(tester.getSize(view), const Size(1010, 650));
    expect(MediaQuery.sizeOf(tester.element(view)), const Size(1010, 650));
    await send([1110, 900]);
    expect(tester.getSize(view), const Size(740, 600));
    expect(tester.getSize(find.byKey(const Key('sidebar'))).width, 68);
    await send([2048, 1440]);
    expect(tester.getSize(view), const Size(1180, 800));
    await send([1350, 850]);
    await send(null);
    expect(tester.getSize(view), const Size(1180, 800));
    expect(find.byKey(const Key('match-100014')), findsOneWidget);
    expect(
      feeds.paths.where((s) => s.endsWith('/match-history')),
      hasLength(count),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    expect(registrations, [true, false]);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('缩放窗口不重建后台搜索表单，返回窄窗后保留查询草稿', (tester) async {
    final desk = await openAtlas(tester);
    desk.select(Section.matches);
    await tester.pumpAndSettle();
    final input = find.byKey(const Key('lookup'), skipOffstage: false);
    await tester.enterText(input, '测试草稿');
    desk.select(Section.settings);
    await tester.pumpAndSettle();
    final hidden = tester.widget<TextField>(input);
    for (final w in [1170, 1130, 1070, 765, 500]) {
      tester.view.physicalSize = Size(w.toDouble(), 700);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input), same(hidden));
    }
    desk.select(Section.matches);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(input).controller!.text, '测试草稿');
    expect(tester.takeException(), isNull);
  });

  testWidgets('紧凑布局只插值可见间距，主题和导航保持不变，关闭动画后立即到达', (tester) async {
    final repo = TestAppearanceRepository();
    final desk = await openAtlas(tester, appearance: repo);
    desk.select(Section.settings);
    await tester.pumpAndSettle();
    final item = find.text('紧凑布局');
    final theme = Theme.of(tester.element(item));
    final rail = find.byKey(const ValueKey('nav-我的'));
    double position() => tester.getCenter(rail).dy;
    final before = position();
    await tester.tap(item);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 65));
    final midway = position();
    expect(Theme.of(tester.element(item)), equals(theme));
    await tester.pumpAndSettle();
    expect(midway, inExclusiveRange(position(), before));
    expect(tester.element(item).luma.gap, 12);
    expect(repo.value.compact, isTrue);
    await tester.tap(find.text('过渡动画'));
    await tester.pumpAndSettle();
    await tester.tap(item);
    await tester.pump();
    expect(position(), before);
    expect(tester.takeException(), isNull);
  });
  testWidgets('圆角面板滑到底时，鼠标可命中的滑块下缘留在圆角上方', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    for (final compact in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.build(),
          home: Scaffold(
            body: LumaDensityScope(
              compact: compact,
              child: Center(
                child: SizedBox(
                  width: 350,
                  height: 240,
                  child: LumaPanel(
                    padding: EdgeInsets.zero,
                    child: Expanded(
                      child: ListView.builder(
                        controller: scroll,
                        itemExtent: 40,
                        itemCount: 50,
                        itemBuilder: (_, i) => Text('样本 $i'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      final bar = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.foregroundPainter is ScrollbarPainter,
      );
      final painter =
          tester.widget<CustomPaint>(bar).foregroundPainter!
              as ScrollbarPainter;
      final box = tester.getSize(bar);
      final radius = tester.element(find.byType(ListView)).luma.radius;
      final x = box.width - painter.crossAxisMargin - painter.thickness / 2;
      bool hit(double distance) => painter.hitTestOnlyThumbInteractive(
        Offset(x, box.height - distance),
        PointerDeviceKind.mouse,
      );
      expect(painter.mainAxisMargin, radius);
      expect(hit(radius - 1), isFalse);
      expect(hit(radius + 1), isTrue);
      expect(tester.takeException(), isNull);
      scroll.jumpTo(0);
    }
    await tester.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });
}
