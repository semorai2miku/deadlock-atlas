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

/// 在笔迹上逐点降噪。只修正局部偏差，总位移限制在约一个屏幕像素，
/// 首尾和回折点不动。采样疏密变化时按相邻弦长分配权重。
List<FieldPoint> smoothRoute(List<FieldPoint> raw, double tolerance) {
  if (raw.length < 3) return List.unmodifiable(raw);
  FieldPoint smooth(int i) {
    final a = raw[i - 1], b = raw[i], c = raw[i + 1];
    final before = _length(a, b), after = _length(b, c);
    if (before == 0 || after == 0) return b;
    final alignment =
        ((b.x - a.x) * (c.x - b.x) + (b.y - a.y) * (c.y - b.y)) /
        (before * after);
    if (alignment < -.55) return b;
    final w = before / (before + after);
    final x = (a.x - b.x) * (1 - w) + (c.x - b.x) * w;
    final y = (a.y - b.y) * (1 - w) + (c.y - b.y) * w;
    final distance = sqrt(x * x + y * y);
    if (distance == 0) return b;
    final strength = min(.42, tolerance * .65 / distance);
    return (x: b.x + strength * x, y: b.y + strength * y);
  }

  return List.unmodifiable([
    raw.first,
    for (var i = 1; i < raw.length - 1; i++) smooth(i),
    raw.last,
  ]);
}

double _length(FieldPoint a, FieldPoint b) {
  final x = b.x - a.x, y = b.y - a.y;
  return sqrt(x * x + y * y);
}

typedef RouteHandles = ({FieldPoint from, FieldPoint to});

/// 向心 Catmull–Rom 插值。每个相邻节点区间转换为一个三次贝塞尔段，
/// 让不均匀的鼠标采样保持切线连续，避免把浅弧或 S 弯压成直线。
List<RouteHandles> routeHandles(List<FieldPoint> points) {
  final times = [
    for (var i = 1; i < points.length; i++)
      sqrt(max(1e-8, _length(points[i - 1], points[i]))),
  ];
  FieldPoint tangent(int i) {
    if (i == 0 || i == points.length - 1) {
      final j = i == 0 ? 0 : i - 1;
      final a = points[j], b = points[j + 1], dt = times[j];
      return (x: (b.x - a.x) / dt, y: (b.y - a.y) / dt);
    }
    final a = points[i - 1], b = points[i], c = points[i + 1];
    final left = times[i - 1], right = times[i];
    final w = left / (left + right);
    return (
      x: (b.x - a.x) / left * (1 - w) + (c.x - b.x) / right * w,
      y: (b.y - a.y) / left * (1 - w) + (c.y - b.y) / right * w,
    );
  }

  FieldPoint handle(int i, FieldPoint direction, double dt) => (
    x: points[i].x + direction.x * dt / 3,
    y: points[i].y + direction.y * dt / 3,
  );
  final directions = [for (var i = 0; i < points.length; i++) tangent(i)];
  return List.unmodifiable([
    for (var i = 0; i < times.length; i++)
      (
        from: handle(i, directions[i], times[i]),
        to: handle(i + 1, directions[i + 1], -times[i]),
      ),
  ]);
}

/// 点选与绘制使用同一条曲线。短段使用弦，跨度较大时细分检测。
bool touchesRoute(
  FieldPoint p,
  List<FieldPoint> points,
  List<RouteHandles> handles,
  double unit,
) {
  final square = 100 / (unit * unit);
  for (var i = 0; i < handles.length; i++) {
    final a = points[i],
        b = handles[i].from,
        c = handles[i].to,
        d = points[i + 1];
    final parts = (_length(a, d) * unit / 8).ceil().clamp(1, 64);
    var previous = a;
    for (var j = 1; j <= parts; j++) {
      final t = j / parts, u = 1 - t;
      final next = j == parts
          ? d
          : (
              x:
                  u * u * u * a.x +
                  3 * u * u * t * b.x +
                  3 * u * t * t * c.x +
                  t * t * t * d.x,
              y:
                  u * u * u * a.y +
                  3 * u * u * t * b.y +
                  3 * u * t * t * c.y +
                  t * t * t * d.y,
            );
      if (distanceToSegmentSquared(p, previous, next) <= square) return true;
      previous = next;
    }
  }
  return false;
}
