import 'dart:math';

import 'package:luma/src/atlas/field_map.dart';
import 'package:material_ui/material_ui.dart';

/// All layers share this transform. Zooming at the cursor keeps that location
/// fixed, and flipping the map also flips hit testing and drawing direction.
final class FieldLens {
  const FieldLens(
    this.size,
    this.radius, {
    this.zoom = 1,
    this.pan = Offset.zero,
    this.flipped = false,
  });

  final Size size;
  final int radius;
  final double zoom;
  final Offset pan;
  final bool flipped;
  double get side => max(1, min(size.width, size.height) - 32) * zoom;
  double get unit => side / (2 * radius);
  Offset get center => size.center(Offset.zero) + pan;
  double get sign => flipped ? -1 : 1;
  Rect get bounds => Rect.fromCenter(center: center, width: side, height: side);

  Offset pixel(FieldPoint point) =>
      center + Offset(point.x, -point.y) * unit * sign;
  FieldPoint world(Offset pixel) {
    final delta = (pixel - center) / (unit * sign);
    return (x: delta.dx, y: -delta.dy);
  }

  Offset clamp(Offset offset, double scale) {
    final half = side * scale / zoom / 2;
    final x = max(0.0, half - size.width / 2 + 16);
    final y = max(0.0, half - size.height / 2 + 16);
    return Offset(offset.dx.clamp(-x, x), offset.dy.clamp(-y, y));
  }

  Offset focus(Offset origin, Offset target, double scale) {
    final delta = (center - origin) * (scale / zoom);
    return clamp(target + delta - size.center(Offset.zero), scale);
  }

  @override
  bool operator ==(Object other) =>
      other is FieldLens &&
      size == other.size &&
      radius == other.radius &&
      zoom == other.zoom &&
      pan == other.pan &&
      flipped == other.flipped;
  @override
  int get hashCode => Object.hash(size, radius, zoom, pan, flipped);
}
