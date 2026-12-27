import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/field_plan.dart';
import 'package:luma/src/atlas/field_route.dart';
import 'package:luma/src/desk/field/projection.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const p = (x: 123.0, y: 456.0);
  const q = (x: 444.0, y: 402.0);
  test('翻转视角时选点仍可逆，滚轮缩放以指针为中心', () {
    for (final flip in [true, false]) {
      const size = Size(720, 620);
      final view = FieldLens(size, 10752, flipped: flip);
      final corner = view.pixel(p);
      final offset = view.focus(corner, corner, 2);
      final enlarged = FieldLens(
        size,
        10752,
        pan: offset,
        zoom: 2,
        flipped: flip,
      );
      expect((corner - enlarged.pixel(p)).distance, lessThan(.0001));
      expect(enlarged.world(corner).x, closeTo(p.x, .0001));
      expect(enlarged.world(corner).y, closeTo(p.y, .0001));
      expect(enlarged.clamp(const Offset(2000, -3000), 1), Offset.zero);
    }
  });
  test('同一手势只产生一次撤销，选择和移动都不重排步骤', () {
    final plan = FieldPlan()
      ..hero = 1
      ..tool = PlanTool.position;
    expect(plan.tap(p), isTrue);
    expect(plan.begin(p, unit: .1, radius: 1000), isTrue);
    plan.drag(q);
    expect(plan.current.find(1)!.point, q);
    plan.cancel();
    expect(plan.current.find(1)!.point, p);
    plan.begin(p, unit: .1, radius: 1000);
    plan.drag(q);
    plan.finish();
    plan.tool = PlanTool.route;
    plan.begin((x: 0, y: 0), unit: .1, radius: 5000);
    for (var i = 1; i < 80; i++) {
      plan.drag((x: i * 50.0, y: 0));
    }
    plan.finish();
    final points = plan.current.lines.single.points;
    expect(points, hasLength(80));
    expect(points.first, (x: 0.0, y: 0.0));
    expect(points.last, (x: 3950.0, y: 0.0));
    plan.undo();
    expect(plan.current.lines, isEmpty);
    plan.undo();
    expect(plan.current.find(1)!.point, p);
    plan.undo();
    expect(plan.current.empty, isTrue);
    expect(plan.canUndo, isFalse);
  });
  test('路线减轻抖动并圆滑转角，靠近地图边缘移动保留形状与方向', () {
    final plan = FieldPlan()..tool = PlanTool.route;
    const a = (x: -500.0, y: 0.0), b = (x: 500.0, y: 500.0);
    expect(plan.begin(a, unit: .1, radius: 1000), isTrue);
    for (var i = 1; i <= 50; i++) {
      plan.drag((x: -500.0 + i * 20, y: i.isEven ? 0.0 : 3.0));
    }
    plan.drag(b);
    plan.finish();
    final route = plan.current.lines.single;
    expect(route.points.first, a);
    expect(route.points.last, b);
    expect(route.points.length, 52);
    expect(route.handles.length, 51);
    expect(route.points[2].y, greaterThan(0));
    expect(route.points.any((p) => p.y > 0 && p.x < 500), isTrue);
    expect(plan.hit((x: 30, y: 12), .1), route);
    expect(plan.hit((x: 30, y: 12), 2), isNull);
    plan.select(route, cursor: true);
    plan.begin(a, unit: .1, radius: 1000);
    plan.drag((x: 900, y: 900));
    plan.finish();
    final shifted = plan.current.lines.single;
    for (final (index, point) in route.points.indexed) {
      expect(shifted.points[index].x, closeTo(point.x + 500, .0001));
      expect(shifted.points[index].y, closeTo(point.y + 500, .0001));
    }
    plan.undo();
    expect(plan.current.lines.single, same(route));
  });
  test('浅弧、S 弯和回弯保留首尾、曲率方向与局部峰值', () {
    for (final amplitude in [0.9, 35.0, 90.0]) {
      final raw = [
        for (var i = 0; i <= 100; i++)
          (x: i * 3.0, y: amplitude * sin(i * pi / 50)),
      ];
      final curve = smoothRoute(raw, 1.45);
      expect(curve.length, raw.length);
      expect(curve.first, raw.first);
      expect(curve.last, raw.last);
      expect(curve[25].y, greaterThan(amplitude * .99));
      expect(curve[75].y, lessThan(-amplitude * .99));
      final handles = routeHandles(curve);
      expect(handles.first.from.y, greaterThan(0));
      expect(handles[50].from.y, lessThan(0));
      for (final (i, p) in curve.indexed) {
        expect((raw[i].y - p.y).abs(), lessThan(1));
      }
    }
    const turn = [(x: 0.0, y: 0.0), (x: 10.0, y: 40.0), (x: 0.0, y: 0.0)];
    expect(smoothRoute(turn, 1.45), turn);
    for (final segment in routeHandles([p, p, q, p])) {
      expect(segment.from.x.isFinite && segment.to.y.isFinite, isTrue);
    }
  });

  test('重叠标记能单独删除，移动标记后可撤销且不影响其他对象', () {
    final plan = FieldPlan()..tool = PlanTool.mark;
    plan
      ..tap(p)
      ..tap(p);
    final id = plan.current.pins.last.id;
    plan.remove(plan.current.pins.first.id);
    expect(plan.current.pins.single.id, id);
    plan.toggle(PlanTool.mark);
    expect(plan.tool, isNull);
    expect(plan.tap(q), isFalse);
    plan.begin(p, unit: .1, radius: 1000);
    plan.drag(q);
    plan.finish();
    expect(plan.current.pins.single.point, q);
    plan.undo();
    expect(plan.current.pins.single.point, p);
    plan.undo();
    expect(plan.current.pins, hasLength(2));
  });
  test('双方各最多六人，同一英雄只保留一个位置，清空可撤销', () {
    final plan = FieldPlan()..tool = PlanTool.position;
    for (var team = 0; team < 2; team++) {
      plan.team = team;
      for (var n = 1; n <= 6; n++) {
        plan.hero = team * 6 + n;
        expect(plan.tap(p), isTrue);
      }
      plan.hero = team * 6 + 7;
      expect(plan.tap(q), isFalse);
    }
    plan.hero = 12;
    expect(plan.tap(q), isTrue);
    expect(plan.current.heroes, hasLength(12));
    plan.tool = PlanTool.mark;
    plan.tap(q);
    plan.reset();
    expect(plan.current.empty, isTrue);
    plan.undo();
    expect(plan.current.heroes, hasLength(12));
    expect(plan.current.pins.single.team, 1);
  });
}
