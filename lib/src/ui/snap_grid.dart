import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/scheduler.dart';
import 'package:luma/src/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

/// 适合少量可自定义面板。布局策略由页面传入，指针移动不重新构建卡片内容。
class LumaSnapGrid<T extends Object> extends StatefulWidget {
  const LumaSnapGrid({
    required this.items,
    required this.rows,
    required this.builder,
    required this.onReorder,
    required this.scroll,
    required this.extent,
    this.gap = 12,
    super.key,
  });
  final List<T> items;
  final List<List<T>> Function(List<T>) rows;
  final Widget Function(T) builder;
  final ValueChanged<List<T>> onReorder;
  final ScrollController scroll;
  final double extent;
  final double gap;

  @override
  State<LumaSnapGrid<T>> createState() => _LumaSnapGridState<T>();
}

class _LumaSnapGridState<T extends Object> extends State<LumaSnapGrid<T>>
    with SingleTickerProviderStateMixin {
  final _canvas = GlobalKey();
  final _position = ValueNotifier(Offset.zero);
  late final Ticker _autoScroll = createTicker(_scrollFrame);
  Duration _elapsed = Duration.zero;
  Offset _pointer = Offset.zero;
  Offset _grab = Offset.zero;
  T? _moving;
  int _target = 0;
  // 用按下时的格子判定落点。让位动画不改变命中范围，避免在两格之间反复跳动。
  Map<T, Rect> _anchors = {};

  RenderBox? get _box =>
      _canvas.currentContext?.findRenderObject() as RenderBox?;

  List<T> get _preview {
    final active = _moving;
    if (active == null) return widget.items;
    final result = _anchors.keys.toList()..remove(active);
    result.insert(_target, active);
    return result;
  }

  Map<T, Rect> _layout(double width) {
    final positions = <T, Rect>{};
    final lines = widget.rows(_preview);
    for (final (i, row) in lines.indexed) {
      final w = (width - widget.gap * (row.length - 1)) / row.length;
      for (final (j, item) in row.indexed) {
        positions[item] = Rect.fromLTWH(
          j * (w + widget.gap),
          i * (widget.extent + widget.gap),
          w,
          widget.extent,
        );
      }
    }
    return positions;
  }

  void _start(T item, DragStartDetails start, Map<T, Rect> slots) {
    final box = _box;
    if (box == null || _moving != null) return;
    _anchors = slots;
    _target = slots.keys.toList().indexOf(item);
    _pointer = start.globalPosition;
    _grab = box.globalToLocal(_pointer) - slots[item]!.topLeft;
    _position.value = slots[item]!.topLeft;
    setState(() => _moving = item);
  }

  void _update(DragUpdateDetails details) {
    _pointer = details.globalPosition;
    _track();
    if (!_autoScroll.isActive && _speed() != 0) {
      _elapsed = Duration.zero;
      _autoScroll.start();
    }
  }

  void _track() {
    final box = _box;
    if (box == null || _moving == null) return;
    final at = box.globalToLocal(_pointer);
    final start = _anchors[_moving]!;
    _position.value = Offset(
      (at.dx - _grab.dx).clamp(
        0.0,
        math.max(0.0, box.size.width - start.width),
      ),
      (at.dy - _grab.dy).clamp(
        0.0,
        math.max(0.0, box.size.height - start.height),
      ),
    );
    final cells = _anchors.values;
    if (cells.elementAt(_target).inflate(5).contains(at)) return;
    double distance = double.infinity;
    int nearest = _target;
    for (final (i, cell) in cells.indexed) {
      final dx = at.dx - at.dx.clamp(cell.left, cell.right);
      final dy = at.dy - at.dy.clamp(cell.top, cell.bottom);
      final d = dx * dx + dy * dy;
      if (d < distance) {
        distance = d;
        nearest = i;
      }
    }
    if (nearest != _target) setState(() => _target = nearest);
  }

  double _speed() {
    final box = _box;
    if (box == null || _moving == null || !widget.scroll.hasClients) return 0;
    final Object? viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport is! RenderBox) return 0;
    const zone = 48.0;
    final dy = viewport.globalToLocal(_pointer).dy;
    final bottom = viewport.size.height - dy;
    final position = widget.scroll.position;
    if (dy < zone && position.extentBefore > 0) {
      return -600.0 * (1 - dy / zone).clamp(0.0, 1.0);
    }
    if (bottom < zone && position.extentAfter > 0) {
      return 600.0 * (1 - bottom / zone).clamp(0.0, 1.0);
    }
    return 0;
  }

  void _scrollFrame(Duration elapsed) {
    final velocity = _speed();
    if (velocity == 0) {
      _autoScroll.stop();
      return;
    }
    final ms = (elapsed - _elapsed).inMicroseconds.clamp(0, 33000);
    _elapsed = elapsed;
    final position = widget.scroll.position;
    final target = (position.pixels + velocity * ms / 1e6).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target != position.pixels) {
      widget.scroll.jumpTo(target);
      _track();
    }
  }

  void _end({bool cancel = false}) {
    final item = _moving;
    if (item == null) return;
    final result = _preview;
    _autoScroll.stop();
    setState(() {
      _moving = null;
      _anchors = {};
    });
    if (!cancel && widget.items.indexOf(item) != _target) {
      widget.onReorder(result);
    }
  }

  @override
  void didUpdateWidget(covariant LumaSnapGrid<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 键盘恢复默认等操作可能在鼠标尚未松开时替换草稿。
    if (_moving != null && widget.items != oldWidget.items) {
      _autoScroll.stop();
      _moving = null;
      _anchors = {};
    }
  }

  @override
  void dispose() {
    _autoScroll.dispose();
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final instant = context.reduceMotion;
    final duration = instant
        ? Duration.zero
        : const Duration(milliseconds: 205);
    return LayoutBuilder(
      builder: (context, bounds) {
        final slots = _layout(bounds.maxWidth);
        final active = _moving;
        final slot = slots[active];
        final height = slots.values.lastOrNull?.bottom ?? 0;
        final order = [
          for (final item in slots.keys)
            if (item != active) item,
          ?active,
        ];
        final cards = <T, Widget>{
          for (final item in order)
            item: MouseRegion(
              cursor: item == active
                  ? SystemMouseCursors.grabbing
                  : SystemMouseCursors.grab,
              child: Listener(
                // 已被拖动手势接受的取消事件也可能触发 onPanEnd。优先回滚本次预览。
                onPointerCancel: (_) {
                  if (_moving == item) _end(cancel: true);
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  dragStartBehavior: DragStartBehavior.down,
                  onPanStart: (d) => _start(item, d, slots),
                  onPanUpdate: (event) {
                    if (_moving == item) _update(event);
                  },
                  onPanEnd: (_) {
                    if (_moving == item) _end();
                  },
                  onPanCancel: () {
                    if (_moving == item) _end(cancel: true);
                  },
                  child: AnimatedScale(
                    duration: instant
                        ? Duration.zero
                        : const Duration(milliseconds: 135),
                    scale: item == active ? .985 : 1,
                    curve: Curves.easeOutCubic,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          if (item == active)
                            BoxShadow(
                              color: Colors.black.withValues(alpha: .25),
                              blurRadius: 18,
                              offset: const Offset(0, 7),
                            ),
                        ],
                      ),
                      child: RepaintBoundary(child: widget.builder(item)),
                    ),
                  ),
                ),
              ),
            ),
        };
        // 立即报告新的滚动范围，新增组件可在同一帧滚入视口。让位动画只移动卡片。
        return SizedBox(
          height: height,
          child: ValueListenableBuilder(
            valueListenable: _position,
            builder: (context, point, _) => Stack(
              key: _canvas,
              clipBehavior: Clip.none,
              children: [
                if (slot != null)
                  AnimatedPositioned.fromRect(
                    key: const Key('snap-target'),
                    rect: slot,
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: context.colors.primary.withValues(alpha: .14),
                        border: Border.all(
                          color: context.colors.primary,
                          width: 2,
                        ),
                        borderRadius: BorderRadius.circular(17),
                      ),
                    ),
                  ),
                for (final item in order)
                  AnimatedPositioned.fromRect(
                    key: ValueKey<T>(item),
                    rect: item == active
                        ? point & _anchors[item]!.size
                        : slots[item]!,
                    duration: item == active ? Duration.zero : duration,
                    curve: Curves.easeOutCubic,
                    child: cards[item]!,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
