import 'dart:math';

import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/desk/field/labels.dart';
import 'package:luma/src/desk/field/projection.dart';
import 'package:material_ui/material_ui.dart';

const fieldInk = Color(0xff101923);

/// A vector layer is always available, including the first offline launch.
class TerrainPainter extends CustomPainter {
  TerrainPainter(this.map, this.lens);
  final FieldMap map;
  final FieldLens lens;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = lens.bounds;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final bg = Paint()
      ..shader = const RadialGradient(
        colors: [Color(0xff1c3143), Color(0xff101b29), Color(0xff0c1520)],
        radius: .71,
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bg);
    final count = lens.zoom < 2 ? 20 : 40;
    final grid = lens.side / count;
    for (var i = -count; i <= count; i++) {
      line.color = i % 5 == 0
          ? const Color(0x162fbedf)
          : const Color(0x0f82bce3);
      final x = lens.center.dx + i * grid, y = lens.center.dy + i * grid;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    final outline = RRect.fromRectAndRadius(frame, const Radius.circular(26));
    canvas.drawRRect(outline, line..color = const Color(0x325884a0));
    for (final k in [-1, 1]) {
      final center = lens.pixel((x: 1280.0 * k, y: 9400.0 * k));
      final color = fieldTeam(k > 0 ? 1 : 0);
      final area = Rect.fromCircle(center: center, radius: lens.side * .217);
      canvas.drawCircle(
        center,
        area.width / 2,
        Paint()
          ..shader = RadialGradient(
            colors: [color.withValues(alpha: .17), color.withValues(alpha: 0)],
          ).createShader(area),
      );
      for (final f in [.094, .127]) {
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: lens.side * f),
          .5 * pi * k * lens.sign - pi * .32,
          pi * .64,
          false,
          line..color = color.withValues(alpha: .28),
        );
      }
    }
    final middle = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final scale in [.054, .07]) {
      canvas.drawCircle(
        lens.center,
        lens.side * scale,
        middle..color = const Color(0x435888a6),
      );
    }
  }

  @override
  bool shouldRepaint(TerrainPainter old) => old.map != map || old.lens != lens;
}

class LanePainter extends CustomPainter {
  LanePainter(this.map, this.lens, {this.lane});
  final Lane? lane;
  final FieldMap map;
  final FieldLens lens;
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    for (final route in map.lanes.entries) {
      if (lane != null && route.key != lane) continue;
      final points = route.value.map(lens.pixel).toList();
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (var i = 1; i < points.length - 1; i++) {
        final p = points[i], mid = (p + points[i + 1]) / 2;
        path.quadraticBezierTo(p.dx, p.dy, mid.dx, mid.dy);
      }
      path.lineTo(points.last.dx, points.last.dy);
      final color = laneColor(route.key);
      final scale = sqrt(lens.zoom);
      canvas.drawPath(
        path,
        line
          ..color = const Color(0xbd13202e)
          ..strokeWidth = 11 * scale,
      );
      canvas.drawPath(
        path,
        line
          ..color = color.withValues(alpha: .18)
          ..strokeWidth = 7 * scale,
      );
      canvas.drawPath(
        path,
        line
          ..color = color.withValues(alpha: .89)
          ..strokeWidth = 1.8 * scale,
      );
      for (final direction in [0, 1]) {
        final p =
            points[direction == 1
                ? points.length * 3 ~/ 4
                : points.length ~/ 4];
        canvas.drawCircle(p, 3 * scale, Paint()..color = fieldInk);
        canvas.drawCircle(
          p,
          2.4 * scale,
          line
            ..color = color
            ..strokeWidth = 1.6,
        );
      }
    }
  }

  @override
  bool shouldRepaint(LanePainter old) =>
      old.map != map || old.lens != lens || old.lane != lane;
}
