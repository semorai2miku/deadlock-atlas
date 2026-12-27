import 'dart:math';

import 'package:luma/src/atlas/field_map.dart';

double distanceToSegmentSquared(FieldPoint p, FieldPoint a, FieldPoint b) {
  final dx = b.x - a.x, dy = b.y - a.y;
  final span = dx * dx + dy * dy;
  final t = span == 0
      ? 0.0
      : (((p.x - a.x) * dx + (p.y - a.y) * dy) / span).clamp(0.0, 1.0);
  final x = p.x - a.x - t * dx, y = p.y - a.y - t * dy;
  return x * x + y * y;
}

/// 只在松开指针后处理。先按屏幕误差简化连续采样，再对折角做两轮局部切角。
/// 限制每次切角距离，避免一条长直线把拐弯的位置推远。
List<FieldPoint> smoothRoute(List<FieldPoint> raw, double tolerance) {
  if (raw.length <= 2) return List.unmodifiable(raw);
  final keep = <int>{0, raw.length - 1};
  final work = [(0, raw.length - 1)];
  while (work.isNotEmpty) {
    final (start, end) = work.removeLast();
    var best = tolerance * tolerance;
    var split = -1;
    for (var i = start + 1; i < end; i++) {
      final d = distanceToSegmentSquared(raw[i], raw[start], raw[end]);
      if (d > best) {
        best = d;
        split = i;
      }
    }
    if (split < 0) continue;
    keep.add(split);
    work.add((start, split));
    work.add((split, end));
  }

  FieldPoint toward(FieldPoint from, FieldPoint to) {
    final dx = to.x - from.x, dy = to.y - from.y;
    final t = min(.25, tolerance * 4 / max(1, sqrt(dx * dx + dy * dy)));
    return (x: from.x + t * dx, y: from.y + t * dy);
  }

  var route = [for (final i in keep.toList()..sort()) raw[i]];
  for (var pass = 0; pass < 2 && route.length > 2; pass++) {
    route = [
      route.first,
      for (var i = 1; i < route.length - 1; i++) ...[
        toward(route[i], route[i - 1]),
        toward(route[i], route[i + 1]),
      ],
      route.last,
    ];
  }
  return List.unmodifiable(route);
}
