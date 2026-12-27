import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// 同一组子节点按行排布，保留 State 和真实内容高度。拖动时额外的首个子节点
/// 是落点标记，活动面板最后绘制，其他面板按当前布局插值让位。
class SnapLayout extends MultiChildRenderObjectWidget {
  const SnapLayout({required this.spec, required super.children, super.key});

  final SnapLayoutSpec spec;

  @override
  RenderSnapLayout createRenderObject(BuildContext context) =>
      RenderSnapLayout(spec);

  @override
  void updateRenderObject(BuildContext context, RenderSnapLayout renderObject) {
    renderObject.spec = spec;
  }
}

typedef SnapLayoutSpec = ({
  List<int> columns,
  double gap,
  double? extent,
  int? active,
  Rect? dragging,
  double progress,
  int motion,
});

class _Cell extends ContainerBoxParentData<RenderBox> {
  Offset? origin;
  Offset? target;

  int? _motion;

  void place(Offset destination, SnapLayoutSpec spec) {
    // 快速换位或提前松手会重启动画。即使目标格没变也从当前画面接着走。
    if (target != destination || _motion != spec.motion) {
      _motion = spec.motion;
      origin = target == null ? destination : offset;
      target = destination;
    }
    offset = Offset.lerp(origin, destination, spec.progress)!;
  }
}

class RenderSnapLayout extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _Cell>,
        RenderBoxContainerDefaultsMixin<RenderBox, _Cell> {
  RenderSnapLayout(this._spec);
  SnapLayoutSpec _spec;
  set spec(SnapLayoutSpec next) {
    if (_spec == next) return;
    _spec = next;
    markNeedsLayout();
  }

  final slots = <Rect>[];
  RenderBox? _dragging;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _Cell) child.parentData = _Cell();
  }

  @override
  void performLayout() {
    final spec = _spec;
    final width = constraints.maxWidth;
    final marker = spec.active == null ? null : firstChild;
    var next = marker == null ? firstChild : childAfter(marker);
    double top = 0;
    slots.clear();
    _dragging = null;
    for (final count in spec.columns) {
      final cellWidth = (width - spec.gap * (count - 1)) / count;
      var rowHeight = 0.0;
      for (var column = 0; column < count; column++) {
        final child = next!;
        next = childAfter(child);
        final active = slots.length == spec.active;
        final position = Offset((cellWidth + spec.gap) * column, top);
        child.layout(
          BoxConstraints.tightFor(
            width: active ? spec.dragging!.width : cellWidth,
            height: spec.extent,
          ),
          parentUsesSize: true,
        );
        final height = child.size.height;
        if (height > rowHeight) rowHeight = height;
        slots.add(position & Size(cellWidth, height));
        final cell = child.parentData! as _Cell;
        if (active) {
          _dragging = child;
          cell.offset = spec.dragging!.topLeft;
          // 松手后，即使落点没有改变，也要从鼠标位置归位。
          cell.target = cell.offset;
          marker!.layout(BoxConstraints.tight(slots.last.size));
          (marker.parentData! as _Cell).place(position, spec);
        } else {
          cell.place(position, spec);
        }
      }
      top += rowHeight + spec.gap;
    }
    size = constraints.constrain(Size(width, top));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void paintCell(RenderBox child) {
      final cell = child.parentData! as _Cell;
      context.paintChild(child, offset + cell.offset);
    }

    for (var child = firstChild; child != null; child = childAfter(child)) {
      if (child != _dragging) paintCell(child);
    }
    if (_dragging case final active?) paintCell(active);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
