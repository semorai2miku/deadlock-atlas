import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/scheduler.dart';
import 'package:luma/src/ui/snap_layout.dart';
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
    this.extent,
    this.editable = true,
    this.gap = 12,
    super.key,
  });
  final List<T> items;
  final List<List<T>> Function(List<T>) rows;
  final Widget Function(T) builder;
  final ValueChanged<List<T>> onReorder;
  final ScrollController scroll;
  final double? extent;
  final bool editable;
  final double gap;

  @override
  State<LumaSnapGrid<T>> createState() => _LumaSnapGridState<T>();
}

class _LumaSnapGridState<T extends Object> extends State<LumaSnapGrid<T>>
    with TickerProviderStateMixin {
  late final _movement = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 195),
  );
  late final _changes = Listenable.merge([_movement, _position]);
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

  void _start(T item, DragStartDetails start) {
    final box = _box;
    if (box is! RenderSnapLayout || _moving != null || !widget.editable) return;
    if (box.slots.length != widget.items.length) return;
    final slots = Map<T, Rect>.fromIterables(widget.items, box.slots);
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
    if (nearest != _target) {
      _animate();
      setState(() => _target = nearest);
    }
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
    _animate();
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

  bool _instant = false;
  int _motion = 0;

  void _animate() {
    _motion++;
    if (!_instant) unawaited(_movement.forward(from: 0));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _instant = context.reduceMotion;
    if (_instant) _movement.value = 1;
  }

  @override
  void didUpdateWidget(covariant LumaSnapGrid<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 键盘恢复默认等操作可能在鼠标尚未松开时替换草稿。
    if (widget.items != oldWidget.items) _animate();
    if (_moving != null &&
        (!widget.editable || widget.items != oldWidget.items)) {
      _autoScroll.stop();
      _moving = null;
      _anchors = {};
    }
  }

  @override
  void dispose() {
    _autoScroll.dispose();
    _movement.dispose();
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lines = widget.rows(_preview);
    final order = lines.expand((line) => line).toList();
    final columns = [for (final row in lines) row.length];
    final active = _moving;
    final children = [
      if (active != null)
        IgnorePointer(
          key: const Key('snap-target'),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: context.colors.primary.withValues(alpha: .12),
              border: Border.all(color: context.colors.primary, width: 2),
              borderRadius: BorderRadius.circular(context.luma.radius),
            ),
          ),
        ),
      for (final item in order) _card(item),
    ];
    return AnimatedBuilder(
      animation: _changes,
      builder: (_, _) => SnapLayout(
        key: _canvas,
        spec: (
          columns: columns,
          gap: widget.gap,
          extent: widget.extent,
          active: active == null ? null : order.indexOf(active),
          dragging: active == null
              ? null
              : _position.value & _anchors[active]!.size,
          motion: _motion,
          progress: Curves.easeOutCubic.transform(_movement.value),
        ),
        children: children,
      ),
    );
  }

  Widget _card(T item) {
    final enabled = widget.editable;
    final active = item == _moving;
    void cancel() {
      if (_moving == item) _end(cancel: true);
    }

    return MouseRegion(
      key: ValueKey<T>(item),
      cursor: !enabled
          ? MouseCursor.defer
          : active
          ? SystemMouseCursors.grabbing
          : SystemMouseCursors.grab,
      child: Listener(
        onPointerCancel: (_) => cancel(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onPanStart: enabled ? (d) => _start(item, d) : null,
          onPanUpdate: enabled
              ? (event) {
                  if (_moving == item) _update(event);
                }
              : null,
          onPanEnd: enabled
              ? (_) {
                  if (_moving == item) _end();
                }
              : null,
          onPanCancel: enabled ? cancel : null,
          child: AnimatedScale(
            duration: _instant
                ? Duration.zero
                : const Duration(milliseconds: 130),
            scale: active ? .985 : 1,
            curve: Curves.easeOutCubic,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(context.luma.radius),
                boxShadow: [
                  if (active)
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .24),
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
    );
  }
}
