import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/atlas/field_route.dart';

enum PlanTool { position, route, mark }

/// id 不随排序和删除变化。地图和列表使用同一份对象、同一套编号。
sealed class PlanStep {
  const PlanStep(this.id, this.team);
  final int id;
  final int team;
  Iterable<FieldPoint> get vertices;
  PlanStep shift(FieldPoint Function(FieldPoint) translate);
}

final class PlanHero extends PlanStep {
  const PlanHero(super.id, super.team, this.hero, this.point);
  final int hero;
  final FieldPoint point;
  @override
  Iterable<FieldPoint> get vertices => [point];
  @override
  PlanHero shift(FieldPoint Function(FieldPoint) translate) =>
      PlanHero(id, team, hero, translate(point));
}

final class PlanPin extends PlanStep {
  const PlanPin(super.id, super.team, this.point);
  final FieldPoint point;
  @override
  Iterable<FieldPoint> get vertices => [point];
  @override
  PlanPin shift(FieldPoint Function(FieldPoint) translate) =>
      PlanPin(id, team, translate(point));
}

final class PlanLine extends PlanStep {
  const PlanLine(super.id, super.team, this.points);
  final List<FieldPoint> points;
  @override
  Iterable<FieldPoint> get vertices => points;
  @override
  PlanLine shift(FieldPoint Function(FieldPoint) translate) =>
      PlanLine(id, team, List.unmodifiable(points.map(translate)));
}

final class PlanSnapshot {
  const PlanSnapshot([this.steps = const []]);
  final List<PlanStep> steps;
  Iterable<PlanHero> get heroes => steps.whereType<PlanHero>();
  Iterable<PlanPin> get pins => steps.whereType<PlanPin>();
  Iterable<PlanLine> get lines => steps.whereType<PlanLine>();
  bool get empty => steps.isEmpty;
  PlanHero? find(int? hero) => heroes.where((h) => h.hero == hero).firstOrNull;
  PlanStep? byId(int? id) =>
      id == null ? null : steps.where((s) => s.id == id).firstOrNull;

  PlanSnapshot without(int id) =>
      PlanSnapshot(List.unmodifiable(steps.where((s) => s.id != id)));

  PlanSnapshot put(PlanStep step) {
    final index = steps.indexWhere((s) => s.id == step.id);
    final next = steps.toList();
    if (index >= 0) {
      next[index] = step;
    } else {
      next.add(step);
    }
    return PlanSnapshot(List.unmodifiable(next));
  }
}

/// 拖动只更新临时结果，松手才生成一次撤销记录。
final class FieldPlan {
  final _undo = <PlanSnapshot>[];
  PlanSnapshot _saved = const PlanSnapshot();
  PlanSnapshot? _preview;
  PlanSnapshot get current => _preview ?? _saved;
  bool get canUndo => _undo.isNotEmpty;

  int team = 0;
  int? hero;
  PlanTool? _tool;
  PlanTool? get tool => _tool;
  int _serial = 0;
  int? _selected;
  int? get selected => _selected;
  final _path = <FieldPoint>[];
  List<FieldPoint> get sketch => _path;
  double _tolerance = 1;
  PlanStep? _moving;
  FieldPoint? _anchor;
  double _limit = 0;

  set tool(PlanTool? next) {
    cancel();
    _tool = next;
    _selected = null;
  }

  void toggle(PlanTool value) => tool = tool == value ? null : value;

  void select(PlanStep? step, {bool cursor = false}) {
    cancel();
    if (cursor) _tool = null;
    _selected = step?.id;
    if (step is PlanHero) {
      hero = step.hero;
      team = step.team;
    }
  }

  bool get full =>
      _saved.heroes.where((p) => p.team == team && p.hero != hero).length >= 6;

  void _save(PlanSnapshot next) {
    _undo.add(_saved);
    if (_undo.length > 48) _undo.removeAt(0);
    _saved = next;
    if (next.byId(_selected) == null) _selected = null;
    cancel();
  }

  void cancel() {
    _preview = null;
    _path.clear();
    _anchor = null;
    _moving = null;
  }

  void undo() {
    cancel();
    _selected = null;
    if (_undo.isNotEmpty) _saved = _undo.removeLast();
  }

  void reset() {
    if (!_saved.empty) _save(const PlanSnapshot());
  }

  void remove(int id) {
    if (_saved.byId(id) != null) _save(_saved.without(id));
  }

  bool tap(FieldPoint point) {
    switch (_tool) {
      case PlanTool.position:
        if (hero == null || full) return false;
        final id = _saved.find(hero)?.id ?? ++_serial;
        _selected = id;
        _save(_saved.put(PlanHero(id, team, hero!, point)));
      case PlanTool.mark:
        if (_saved.pins.length >= 32) return false;
        _selected = null;
        _save(_saved.put(PlanPin(++_serial, team, point)));
      case null || PlanTool.route:
        return false;
    }
    return true;
  }

  /// 以屏幕像素定义点选范围，缩放和翻转后仍与画面一致。
  PlanStep? hit(FieldPoint point, double unit) {
    final steps = current.steps.reversed;
    bool near(FieldPoint p, double pixels) {
      final x = point.x - p.x, y = point.y - p.y;
      return (x * x + y * y) * unit * unit <= pixels * pixels;
    }

    bool onLine(PlanLine line) {
      final path = line.points;
      if (near(path.first, 12)) return true;
      final square = 100 / (unit * unit);
      for (var i = 1; i < path.length; i++) {
        if (distanceToSegmentSquared(point, path[i - 1], path[i]) <= square) {
          return true;
        }
      }
      return false;
    }

    if (current.byId(_selected) case final PlanLine active) {
      if (onLine(active)) return active;
    }
    for (final item in steps.whereType<PlanHero>()) {
      if (near(item.point, 21)) return item;
    }
    for (final item in steps.whereType<PlanPin>()) {
      if (near(item.point, 15)) return item;
    }
    return steps.whereType<PlanLine>().where(onLine).firstOrNull;
  }

  bool begin(FieldPoint start, {required double unit, required int radius}) {
    cancel();
    final hitStep = hit(start, unit);
    if (hitStep != null &&
        (tool == null ||
            hitStep.id == _selected ||
            (tool == PlanTool.position && hitStep is PlanHero) ||
            (tool == PlanTool.mark && hitStep is PlanPin))) {
      select(hitStep);
      _moving = hitStep;
      _anchor = start;
      _limit = radius.toDouble();
      return true;
    }
    if (tool != PlanTool.route || _saved.lines.length >= 64) return false;
    _selected = null;
    _tolerance = 1.45 / unit;
    _path.add(start);
    return true;
  }

  void drag(FieldPoint point) {
    final moving = _moving;
    if (moving != null) {
      // 从手势起点计算整体偏移，边界处也保持路线形状。
      var dx = point.x - _anchor!.x, dy = point.y - _anchor!.y;
      for (final v in moving.vertices) {
        dx = dx.clamp(-_limit - v.x, _limit - v.x);
        dy = dy.clamp(-_limit - v.y, _limit - v.y);
      }
      _preview = dx == 0 && dy == 0
          ? null
          : _saved.put(moving.shift((v) => (x: v.x + dx, y: v.y + dy)));
    } else if (_path.isNotEmpty) {
      final last = _path.last;
      final dx = last.x - point.x, dy = last.y - point.y;
      if (dx * dx + dy * dy < _tolerance * _tolerance) return;
      if (_path.length >= 512) {
        // 保留首尾，长笔画仍然可以一直画到鼠标松开处。
        final shorter = [for (var i = 0; i < _path.length; i += 2) _path[i]];
        _path
          ..clear()
          ..addAll(shorter);
      }
      _path.add(point);
    }
  }

  void finish() {
    final next = _preview;
    if (next != null) {
      _save(next);
    } else if (_path.length > 1) {
      final route = smoothRoute(_path, _tolerance);
      _save(_saved.put(PlanLine(++_serial, team, route)));
    } else {
      cancel();
    }
  }
}
