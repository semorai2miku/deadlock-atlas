import 'dart:math';

import 'package:luma/src/atlas/field_replay.dart';
import 'package:luma/src/desk/field/labels.dart';
import 'package:luma/src/desk/field/projection.dart';
import 'package:luma/src/desk/field/terrain.dart';
import 'package:material_ui/material_ui.dart';

typedef TrackMarker = ({
  FieldTrack track,
  Offset anchor,
  Offset center,
  double size,
  int? health,
});

/// Keep the measured point fixed. Only the portrait label can move to a free
/// position, with a short line back to the sample in crowded fights.
List<TrackMarker> placeTracks(
  FieldReplay replay,
  FieldLens lens,
  int second, {
  int? selected,
  required bool deaths,
}) {
  final size = (lens.side * .054).clamp(18.0, 30.0);
  final obstacles = <({Offset center, double radius})>[
    if (deaths)
      for (final e in replay.deaths)
        if (second >= e.second && second - e.second <= 6)
          (center: lens.pixel(e.position), radius: 12),
  ];
  final markers = <TrackMarker>[];
  final order = [
    ?replay.bySlot(selected),
    ...replay.tracks.where((t) => t.slot != selected),
  ];
  for (final track in order) {
    final sample = replay.at(track, second);
    final point = sample?.point;
    if (point == null) continue;
    final anchor = lens.pixel(point);
    if (!(Offset.zero & lens.size).inflate(4).contains(anchor)) continue;
    final diameter = track.slot == selected ? size + 6 : size;
    final r = diameter / 2 + 1;
    final view = (Offset.zero & lens.size).deflate(r + 1);
    bool clear(Offset p) =>
        view.contains(p) &&
        obstacles.every((o) {
          final gap = o.radius + r;
          return (p - o.center).distanceSquared >= gap * gap;
        });

    var center = anchor;
    if (!clear(center)) {
      // Constant directions per slot prevent arbitrary swaps between frames.
      final phase = track.slot * 2.399963;
      search:
      for (var ring = 1; ring <= 6; ring++) {
        final distance = (r * .77) * ring;
        final n = ring * 6;
        for (var i = 0; i < n; i++) {
          final test =
              anchor + Offset.fromDirection(phase + 2 * pi * i / n, distance);
          if (clear(test)) {
            center = test;
            break search;
          }
        }
      }
    }
    obstacles.add((center: center, radius: r));
    markers.add((
      track: track,
      anchor: anchor,
      center: center,
      size: diameter,
      health: sample?.health,
    ));
  }
  return markers;
}

class MarkerLinks extends CustomPainter {
  const MarkerLinks(this.markers);
  final List<TrackMarker> markers;
  @override
  void paint(Canvas canvas, Size size) {
    for (final marker in markers) {
      if (marker.anchor == marker.center) continue;
      final pen = Paint()
        ..color = fieldInk
        ..strokeWidth = 3;
      canvas.drawLine(marker.anchor, marker.center, pen);
      pen
        ..color = fieldTeam(marker.track.team)
        ..strokeWidth = 1.2;
      canvas.drawLine(marker.anchor, marker.center, pen);
      canvas.drawCircle(marker.anchor, 2.4, pen);
    }
  }

  @override
  bool shouldRepaint(MarkerLinks old) => old.markers != markers;
}
