import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/field_plan.dart';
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
  test('拖动英雄与画线各只提交一步，取消编辑恢复原位置', () {
    final plan = FieldPlan()..hero = 1;
    expect(plan.tap(p), isTrue);
    plan.drag(q);
    expect(plan.current.find(1)!.point, q);
    plan.cancel();
    expect(plan.current.find(1)!.point, p);
    plan.drag(q);
    plan.finish();
    plan.tool = PlanTool.vision;
    plan.tap(p);
    expect(plan.current.find(1)!.facing, isNotNull);
    plan.undo();
    expect(plan.current.find(1)!.facing, isNull);
    plan.tool = PlanTool.route;
    for (var i = 0; i < 80; i++) {
      plan.drag((x: i * 50.0, y: 0));
    }
    plan.finish();
    expect(plan.current.lines.single.points, hasLength(80));
    plan.undo();
    expect(plan.current.lines, isEmpty);
    plan.undo();
    expect(plan.current.find(1)!.point, p);
    plan.undo();
    expect(plan.current.empty, isTrue);
    expect(plan.canUndo, isFalse);
  });
  test('双方各最多六人，同一英雄只保留一个位置，清空可撤销', () {
    final plan = FieldPlan();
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
