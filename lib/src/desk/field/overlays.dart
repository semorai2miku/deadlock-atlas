import 'dart:math';

import 'package:luma/src/atlas/field_plan.dart';
import 'package:luma/src/atlas/field_replay.dart';
import 'package:luma/src/desk/field/labels.dart';
import 'package:luma/src/desk/field/markers.dart';
import 'package:luma/src/desk/field/projection.dart';
import 'package:luma/src/desk/field/terrain.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

class PlanPainter extends CustomPainter {
  PlanPainter(this.plan, this.lens, this.type);
  final TextStyle type;
  final FieldPlan plan;
  final FieldLens lens;

  @override
  void paint(Canvas canvas, Size size) {
    final state = plan.current;
    for (final hero in state.heroes) {
      final facing = hero.facing;
      if (facing == null) continue;
      final p = lens.pixel(hero.point);
      final width = plan.angle * pi / 180;
      final start = -facing - width / 2 + (lens.flipped ? pi : 0);
      final distance = plan.range * lens.unit;
      final sector = Rect.fromCircle(center: p, radius: distance);
      final color = fieldTeam(hero.team);
      final region = Path()
        ..moveTo(p.dx, p.dy)
        ..arcTo(sector, start, width, false)
        ..close();
      canvas.drawPath(
        region,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: .54),
              color.withValues(alpha: .13),
            ],
          ).createShader(sector),
      );
      canvas.drawPath(
        region,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = color
          ..strokeWidth = 1.4,
      );
      canvas.drawArc(
        sector,
        start,
        width,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = color
          ..strokeWidth = 3,
      );
    }
    for (final line in state.lines) {
      drawRoute(
        canvas,
        line.points.map(lens.pixel).toList(),
        fieldTeam(line.team),
      );
    }
    for (final (index, pin) in state.pins.indexed) {
      final p = lens.pixel(pin.point);
      final color = fieldTeam(pin.team);
      final marker = TextPainter(
        text: TextSpan(
          text: '${index + 1}',
          style: type.copyWith(
            height: 1,
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: fieldInk,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.drawCircle(p, 14, Paint()..color = fieldInk);
      canvas.drawCircle(p, 12, Paint()..color = color);
      marker.paint(canvas, p - marker.size.center(Offset.zero));
      marker.dispose();
    }
  }

  @override
  bool shouldRepaint(PlanPainter old) => true;
}

class TracksPainter extends CustomPainter {
  TracksPainter(
    this.replay,
    this.lens,
    this.second,
    this.selected,
    this.trails,
    this.deaths,
  );
  final FieldReplay replay;
  final FieldLens lens;
  final int second;
  final int? selected;
  final bool trails;
  final bool deaths;
  @override
  void paint(Canvas canvas, Size size) {
    if (trails) {
      for (final track in replay.tracks) {
        final focus = selected == null || selected == track.slot;
        final points = track.trail(second).map(lens.pixel).toList();
        final color = fieldTeam(track.team);
        for (var i = 1; i < points.length; i++) {
          final alpha = (1 - i / (points.length + 1)) * (focus ? .94 : .28);
          canvas.drawLine(
            points[i - 1],
            points[i],
            Paint()
              ..strokeWidth = focus ? 3.3 : 1.8
              ..strokeCap = StrokeCap.round
              ..color = color.withValues(alpha: alpha),
          );
        }
      }
    }
    if (!deaths) return;
    for (final event in replay.deaths) {
      if (event.second > second) break;
      if (second - event.second > 6) continue;
      final p = lens.pixel(event.position);
      final color = fieldTeam(replay.bySlot(event.slot)?.team ?? 0);
      final pen = Paint()
        ..color = color
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawCircle(p, 10, Paint()..color = fieldInk);
      canvas.drawCircle(p, 12, pen..strokeWidth = 1.6);
      canvas.drawLine(
        p - const Offset(5, 5),
        p + const Offset(5, 5),
        pen..strokeWidth = 2.8,
      );
      canvas.drawLine(p - const Offset(-5, 5), p + const Offset(-5, 5), pen);
    }
  }

  @override
  bool shouldRepaint(TracksPainter old) =>
      old.replay != replay ||
      old.lens != lens ||
      old.second != second ||
      old.selected != selected ||
      old.trails != trails ||
      old.deaths != deaths;
}

/// Keep portraits as widgets so decoding uses the same bounded cache as WIKI.
class FieldPortrait extends StatelessWidget {
  const FieldPortrait({
    required this.hero,
    required this.team,
    required this.focused,
    required this.center,
    this.health,
    this.size,
    super.key,
  });
  final int hero;
  final int team;
  final bool focused;
  final Offset center;
  final int? health;
  final double? size;
  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.read(context);
    final color = fieldTeam(team);
    final side = size ?? (focused ? 38.0 : 30.0);
    return Positioned(
      left: center.dx - side / 2,
      top: center.dy - side / 2,
      child: IgnorePointer(
        child: Column(
          children: [
            Container(
              width: side,
              height: side,
              decoration: BoxDecoration(
                color: fieldInk,
                shape: BoxShape.circle,
                border: Border.all(
                  color: focused ? Colors.white : color,
                  width: 2,
                ),
                boxShadow: focused
                    ? [
                        BoxShadow(
                          color: color.withValues(alpha: .62),
                          blurRadius: 8,
                          spreadRadius: 2,
                        ),
                      ]
                    : null,
              ),
              child: AtlasImage(
                desk.heroes[hero]?.icon,
                label: desk.heroName(hero),
                size: side - 4,
                decodeSize: 38,
                radius: side / 2,
              ),
            ),
            if (health case final value?)
              SizedBox(
                width: side,
                child: LinearProgressIndicator(
                  color: color,
                  backgroundColor: fieldInk,
                  minHeight: 3,
                  value: value / 100,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
