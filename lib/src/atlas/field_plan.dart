import 'dart:math';

import 'package:luma/src/atlas/field_map.dart';

enum PlanTool { position, route, mark, vision, pan }

typedef PlanHero = ({int hero, int team, FieldPoint point, double? facing});
typedef PlanPin = ({int team, FieldPoint point});
typedef PlanLine = ({int team, List<FieldPoint> points});

/// Each completed gesture creates one undo step. A pointer move never copies
/// prior paths or pushes hundreds of intermediate positions onto the undo stack.
final class PlanSnapshot {
  const PlanSnapshot({
    this.heroes = const [],
    this.pins = const [],
    this.lines = const [],
  });
  final List<PlanHero> heroes;
  final List<PlanPin> pins;
  final List<PlanLine> lines;

  bool get empty => heroes.isEmpty && pins.isEmpty && lines.isEmpty;

  PlanHero? find(int? hero) => heroes.where((h) => h.hero == hero).firstOrNull;

  PlanSnapshot without(int hero) => PlanSnapshot(
    heroes: heroes.where((h) => h.hero != hero).toList(),
    pins: pins,
    lines: lines,
  );

  PlanSnapshot place(PlanHero hero) => PlanSnapshot(
    heroes: [
      for (final h in heroes)
        if (h.hero != hero.hero) h,
      hero,
    ],
    pins: pins,
    lines: lines,
  );

  PlanSnapshot pin(int team, FieldPoint point) => PlanSnapshot(
    heroes: heroes,
    lines: lines,
    pins: [...pins.skip(max(0, pins.length - 31)), (team: team, point: point)],
  );

  PlanSnapshot draw(int team, List<FieldPoint> points) => PlanSnapshot(
    heroes: heroes,
    pins: pins,
    lines: [
      ...lines.skip(max(0, lines.length - 63)),
      (team: team, points: List.unmodifiable(points)),
    ],
  );
}

final class FieldPlan {
  final _undo = <PlanSnapshot>[];
  PlanSnapshot _saved = const PlanSnapshot();
  PlanSnapshot? _preview;
  PlanSnapshot get current => _preview ?? _saved;
  bool get canUndo => _undo.isNotEmpty;

  int team = 0;
  int? hero;
  PlanTool tool = PlanTool.position;
  double angle = 86;
  double range = 3200;
  final _path = <FieldPoint>[];

  void select(PlanHero player) {
    hero = player.hero;
    team = player.team;
  }

  bool get full =>
      _saved.heroes.where((p) => p.team == team && p.hero != hero).length >= 6;

  void _save(PlanSnapshot next) {
    _undo.add(_saved);
    if (_undo.length > 48) _undo.removeAt(0);
    _saved = next;
    cancel();
  }

  void cancel() {
    _preview = null;
    _path.clear();
  }

  void undo() {
    cancel();
    if (_undo.isNotEmpty) _saved = _undo.removeLast();
  }

  void reset() {
    if (!_saved.empty) _save(const PlanSnapshot());
  }

  void remove(int id) => _save(_saved.without(id));

  bool tap(FieldPoint point) {
    switch (tool) {
      case PlanTool.position:
        if (hero == null || full) return false;
        _save(
          _saved.place((
            hero: hero!,
            team: team,
            point: point,
            facing: _saved.find(hero)?.facing,
          )),
        );
      case PlanTool.mark:
        _save(_saved.pin(team, point));
      case PlanTool.vision:
        if (_saved.find(hero) == null) {
          if (hero == null || full) return false;
          _save(
            _saved.place((
              hero: hero!,
              team: team,
              point: point,
              facing: team == 0 ? pi / 2 : -pi / 2,
            )),
          );
        } else {
          drag(point);
          finish();
        }
      case PlanTool.route || PlanTool.pan:
        return false;
    }
    return true;
  }

  void drag(FieldPoint point) {
    final player = _saved.find(hero);
    switch (tool) {
      case PlanTool.route:
        if (_path.length >= 512) return;
        if (_path.isNotEmpty) {
          final delta = _path.last;
          if ((delta.x - point.x).abs() + (delta.y - point.y).abs() < 45) {
            return;
          }
        }
        _path.add(point);
        _preview = _saved.draw(team, _path);
      case PlanTool.position:
        if (player == null) return;
        _preview = _saved.place((
          hero: player.hero,
          team: player.team,
          point: point,
          facing: player.facing,
        ));
      case PlanTool.vision:
        if (player == null) return;
        final angle = atan2(point.y - player.point.y, point.x - player.point.x);
        _preview = _saved.place((
          hero: player.hero,
          team: player.team,
          point: player.point,
          facing: angle,
        ));
      case PlanTool.mark || PlanTool.pan:
        break;
    }
  }

  void finish() {
    final next = _preview;
    if (next != null && (tool != PlanTool.route || _path.length > 1)) {
      _save(next);
    } else {
      cancel();
    }
  }
}
