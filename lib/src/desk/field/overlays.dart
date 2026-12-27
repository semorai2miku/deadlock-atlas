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
  PlanPainter(this.plan, this.lens, this.type, {Listenable? motion})
    : activeLayer = motion != null,
      snapshot = plan.current,
      selected = plan.selected,
      super(repaint: motion);

  final bool activeLayer;
  final PlanSnapshot snapshot;
  final int? selected;
  final TextStyle type;
  final FieldPlan plan;
  final FieldLens lens;

  @override
  void paint(Canvas canvas, Size size) {
    final state = activeLayer ? plan.current : snapshot;
    void badge(
      Offset at,
      int number,
      Color color, {
      required bool active,
      required bool line,
    }) {
      final marker = TextPainter(
        text: TextSpan(
          text: '$number',
          style: type.copyWith(
            height: 1,
            fontSize: number >= 100 ? 10 : 12,
            fontWeight: FontWeight.w800,
            color: fieldInk,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final pen = Paint();
      final radius = line ? 10.5 : 12.0;
      if (active) canvas.drawCircle(at, radius + 4, pen..color = Colors.white);
      canvas.drawCircle(at, radius + 2, pen..color = fieldInk);
      canvas.drawCircle(at, radius, pen..color = color);
      marker.paint(canvas, at - marker.size.center(Offset.zero));
      marker.dispose();
    }

    void route(PlanLine line, int number) {
      final pixels = line.points.map(lens.pixel).toList(growable: false);
      final active = line.id == selected;
      final color = fieldTeam(line.team);
      final path = Path()..moveTo(pixels.first.dx, pixels.first.dy);
      for (final (i, pair) in line.handles.indexed) {
        final a = lens.pixel(pair.from),
            b = lens.pixel(pair.to),
            end = pixels[i + 1];
        path.cubicTo(a.dx, a.dy, b.dx, b.dy, end.dx, end.dy);
      }
      drawRoute(canvas, pixels, color, selected: active, curve: path);
      badge(pixels.first, number, color, active: active, line: true);
    }

    if (!activeLayer) {
      for (final (i, step) in state.steps.indexed) {
        if (step is PlanLine && step.id != selected) route(step, i + 1);
      }
    }
    for (final (i, step) in state.steps.indexed) {
      if (activeLayer != (step.id == selected)) continue;
      if (step is PlanPin) {
        badge(
          lens.pixel(step.point),
          i + 1,
          fieldTeam(step.team),
          active: step.id == selected,
          line: false,
        );
      } else if (step is PlanLine && activeLayer) {
        route(step, i + 1);
      }
    }
    if (activeLayer && plan.sketch.length > 1) {
      drawRoute(
        canvas,
        plan.sketch.map(lens.pixel).toList(growable: false),
        fieldTeam(plan.team),
      );
    }
  }

  @override
  bool shouldRepaint(PlanPainter old) =>
      activeLayer ||
      old.activeLayer != activeLayer ||
      old.lens != lens ||
      old.type != type ||
      old.selected != selected ||
      old.snapshot != snapshot;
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
