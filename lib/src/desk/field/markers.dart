import 'dart:math';

import 'package:luma/src/atlas/field_clock.dart';
import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/atlas/field_replay.dart';
import 'package:luma/src/desk/field/labels.dart';
import 'package:luma/src/desk/field/projection.dart';
import 'package:luma/src/desk/field/terrain.dart';
import 'package:material_ui/material_ui.dart';

class SitePainter extends CustomPainter {
  SitePainter({
    required this.sites,
    required this.lens,
    required this.second,
    this.clock,
    this.replay,
    this.selected,
  }) : clockRevision = clock?.revision;

  final int? clockRevision;

  final List<FieldSite> sites;
  final FieldLens lens;
  final int second;
  final FieldClock? clock;
  final FieldReplay? replay;
  final FieldSite? selected;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = (Offset.zero & size).inflate(30);
    for (final site in sites) {
      if (site == selected) continue;
      final p = lens.pixel(site.position);
      if (!frame.contains(p)) continue;
      _draw(canvas, site, p);
    }
    final focus = selected;
    if (focus != null && sites.contains(focus)) {
      final p = lens.pixel(focus.position);
      if (focus.exit case final exit?) {
        drawRoute(canvas, [p, lens.pixel(exit)], siteColor(focus.kind));
      }
      _draw(canvas, focus, p);
    }
  }

  void _draw(Canvas canvas, FieldSite site, Offset p) {
    final phase = clock?.read(site, second).phase;
    final lost = replay?.lost(site, second) ?? false;
    final focus = selected == site;
    final kind = site.kind;
    final side = site.objective?.team ?? (site.position.y < 0 ? 0 : 1);
    final tint = kind.layer == FieldLayer.defenses
        ? fieldTeam(side)
        : siteColor(kind);
    final color = lost
        ? const Color(0xff67717c)
        : (phase == SitePhase.waiting && !focus
              ? Color.lerp(fieldInk, tint, .48)!
              : tint);
    final scale =
        (lens.side / 610).clamp(.65, 1.14) * sqrt(lens.zoom).clamp(1.0, 1.42);
    final r =
        (focus ? 1.27 : 1) *
        scale *
        switch (kind) {
          SiteKind.boss => 13.0,
          SiteKind.core || SiteKind.titan => 9.0,
          SiteKind.crate ||
          SiteKind.statue ||
          SiteKind.reinforced ||
          SiteKind.vent => 3.4,
          SiteKind.urn => 5.0,
          SiteKind.delivery => 7.0,
          _ => 7.8,
        };
    final ink = Paint()..color = fieldInk;
    final fill = Paint()..color = color;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..color = color
      ..strokeWidth = max(1.3, r * .2)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.save();
    canvas.translate(p.dx, p.dy);
    if (focus) {
      canvas.drawCircle(
        Offset.zero,
        r + 8,
        Paint()..color = color.withValues(alpha: .24),
      );
      canvas.drawCircle(
        Offset.zero,
        r + 5,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = Colors.white
          ..strokeWidth = 1.7,
      );
    }
    final rect = Rect.fromCircle(center: Offset.zero, radius: r);
    switch (kind) {
      case SiteKind.weak ||
          SiteKind.medium ||
          SiteKind.strong ||
          SiteKind.vault:
        canvas.drawCircle(Offset.zero, r + 1, ink);
        canvas.drawCircle(Offset.zero, r, line);
        if (kind == SiteKind.vault) {
          canvas.rotate(pi / 4);
          canvas.drawRect(
            Rect.fromCircle(center: Offset.zero, radius: r * .43),
            fill,
          );
        } else {
          final count = kind.index + 1;
          for (var i = 0; i < count; i++) {
            final y = (i - (count - 1) / 2) * r * .43;
            canvas.drawLine(Offset(-r * .37, y), Offset(r * .37, y), line);
          }
        }
      case SiteKind.guardian ||
          SiteKind.walker ||
          SiteKind.core ||
          SiteKind.titan ||
          SiteKind.sentry:
        final shield = Path()
          ..moveTo(-r, -r)
          ..lineTo(r, -r)
          ..lineTo(r, r * .28)
          ..lineTo(0, r * 1.15)
          ..lineTo(-r, r * .28)
          ..close();
        canvas.drawPath(shield, ink);
        canvas.drawPath(shield, line);
        if (lost) {
          canvas.drawLine(Offset(-r, r), Offset(r, -r), line);
        } else if (kind == SiteKind.walker || kind == SiteKind.titan) {
          canvas.drawRect(
            Rect.fromCenter(
              center: Offset(0, -r * .15),
              width: r,
              height: r * .8,
            ),
            fill,
          );
        } else {
          canvas.drawCircle(Offset(0, -r * .1), r * .33, fill);
        }
      case SiteKind.boss || SiteKind.rift || SiteKind.bridge:
        canvas.rotate(pi / 4);
        final box = RRect.fromRectAndRadius(
          rect.deflate(r * .1),
          Radius.circular(r * .26),
        );
        canvas.drawRRect(box, ink);
        canvas.drawRRect(box, line);
        if (kind == SiteKind.boss) {
          canvas.rotate(-pi / 4);
          final crown = Path()
            ..moveTo(-r * .65, -r * .36)
            ..lineTo(-r * .28, -r * .10)
            ..lineTo(0, -r * .62)
            ..lineTo(r * .28, -r * .1)
            ..lineTo(r * .65, -r * .36)
            ..lineTo(r * .44, r * .39)
            ..lineTo(-r * .44, r * .39)
            ..close();
          canvas.drawPath(crown, fill);
        } else {
          canvas.drawCircle(
            Offset.zero,
            r * .34,
            kind == SiteKind.rift ? line : fill,
          );
        }
      case SiteKind.delivery || SiteKind.portal:
        canvas.drawCircle(Offset.zero, r, ink);
        canvas.drawCircle(Offset.zero, r, line);
        canvas.drawCircle(Offset.zero, r * .45, line);
      case SiteKind.shop || SiteKind.health:
        final box = RRect.fromRectAndRadius(rect, Radius.circular(r * .32));
        canvas.drawRRect(box, ink);
        canvas.drawRRect(box, line);
        canvas.drawLine(Offset(-r * .46, 0), Offset(r * .46, 0), line);
        if (kind == SiteKind.health) {
          canvas.drawLine(Offset(0, -r * .46), Offset(0, r * .46), line);
        } else {
          canvas.drawLine(
            Offset(-r * .55, -r * .39),
            Offset(r * .55, -r * .39),
            line,
          );
        }
      case SiteKind.rope || SiteKind.jump || SiteKind.vent || SiteKind.veil:
        canvas.drawCircle(Offset.zero, r, ink);
        canvas.drawPath(
          Path()
            ..moveTo(-r * .6, r * .18)
            ..lineTo(0, -r * .6)
            ..lineTo(r * .6, r * .18),
          line,
        );
        canvas.drawLine(Offset(0, -r * .45), Offset(0, r * .58), line);
      default:
        canvas.drawCircle(Offset.zero, r + 1, ink);
        if (kind == SiteKind.statue) {
          canvas.rotate(pi / 4);
          canvas.drawRect(rect.deflate(r * .14), fill);
        } else {
          canvas.drawCircle(Offset.zero, r, fill);
        }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SitePainter old) {
    if (old.sites != sites ||
        old.lens != lens ||
        old.selected != selected ||
        old.clock != clock ||
        old.clockRevision != clockRevision ||
        old.replay != replay) {
      return true;
    }
    if (old.second == second) return false;
    if (clock?.markersChanged(old.second, second) == true) return true;
    return replay?.destroyed.values.any(
          (at) => (at <= old.second) != (at <= second),
        ) ??
        false;
  }
}

void drawRoute(
  Canvas canvas,
  List<Offset> points,
  Color color, {
  bool selected = false,
  Path? curve,
}) {
  if (points.length < 2) return;
  final path = curve ?? (Path()..addPolygon(points, false));
  final pen = Paint()
    ..color = fieldInk
    ..strokeWidth = 6
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round;
  if (selected) {
    canvas.drawPath(
      path,
      pen
        ..color = color.withValues(alpha: .28)
        ..strokeWidth = 17,
    );
    canvas.drawPath(
      path,
      pen
        ..color = Colors.white
        ..strokeWidth = 9,
    );
    pen
      ..color = fieldInk
      ..strokeWidth = 7;
  }
  canvas.drawPath(path, pen);
  canvas.drawPath(
    path,
    pen
      ..color = color
      ..strokeWidth = selected ? 4.5 : 3,
  );
  final end = points.last;
  final from = points.lastWhere(
    (p) => (p - end).distance > 10,
    orElse: () => points.first,
  );
  canvas.save();
  canvas.translate(end.dx, end.dy);
  canvas.rotate((end - from).direction);
  canvas.drawPath(
    Path()
      ..moveTo(-9, -6)
      ..lineTo(1, 0)
      ..lineTo(-9, 6),
    pen,
  );
  canvas.restore();
}
