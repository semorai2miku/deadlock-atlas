// 仅在预览工具中逐帧渲染测试应用，不录制桌面，也不依赖系统视频编码器。
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;

Future<void> recordDashboard(WidgetTester tester, GlobalKey boundary) async {
  const fps = 40;
  const frameMs = 1000 ~/ fps;
  const moving = 24;
  const settling = 10;
  final encoder = image.PngEncoder(level: 5)
    ..start(1 + 2 * (moving + settling));
  final canvas = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(boundary),
  );

  Future<void> capture({int hold = frameMs}) async {
    await tester.runAsync(() async {
      final snapshot = await canvas.toImage(pixelRatio: .8);
      try {
        final data = (await snapshot.toByteData())!;
        encoder.addFrame(
          image.Image.fromBytes(
            width: snapshot.width,
            height: snapshot.height,
            bytes: data.buffer,
            bytesOffset: data.offsetInBytes,
            numChannels: 4,
            frameDuration: hold,
          ),
        );
      } finally {
        snapshot.dispose();
      }
    });
  }

  final recent = find.byKey(const ValueKey('enabled-recent'));
  final leaders = find.byKey(const ValueKey('enabled-leaders'));
  await capture(hold: 450);
  // 来回交换两次，结束时与第一帧完全相同。
  for (var pass = 0; pass < 2; pass++) {
    final from = tester.getCenter(recent);
    final to = tester.getCenter(leaders);
    final gesture = await tester.startGesture(
      from,
      kind: ui.PointerDeviceKind.mouse,
    );
    for (var n = 1; n <= moving; n++) {
      final t = n / moving;
      await gesture.moveTo(
        Offset.lerp(from, to, .8 * Curves.easeInOut.transform(t))! -
            Offset(0, 36 * math.sin(t * math.pi * .8)),
      );
      await tester.pump(const Duration(milliseconds: frameMs));
      await capture();
    }
    expect(find.byKey(const Key('snap-target')), findsOneWidget);
    await gesture.up();
    await tester.pump();
    for (var n = 1; n <= settling; n++) {
      await tester.pump(const Duration(milliseconds: frameMs));
      await capture(hold: n == settling ? 550 : frameMs);
    }
    expect(tester.getCenter(recent), Offset(to.dx, from.dy));
    expect(tester.getCenter(leaders), Offset(from.dx, to.dy));
    expect(tester.takeException(), isNull);
  }
  final file = File('build/atlas-previews/dashboard-motion.png');
  await tester.runAsync(() => file.writeAsBytes(encoder.finish()!));
}
