import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:luma/luma_ui.dart';
import 'package:material_ui/material_ui.dart';

/// 只在页面左缘或标题区域开始拖动。正文选字、时间轴和横向列表保留原手势。
class MouseBack extends StatefulWidget {
  const MouseBack({required this.child, this.onBack, super.key});
  final Widget child;
  final VoidCallback? onBack;

  @override
  State<MouseBack> createState() => _MouseBackState();
}

class _MouseBackState extends State<MouseBack>
    with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 145),
  );

  void _reset() {
    if (context.reduceMotion) {
      _progress.value = 0;
    } else {
      unawaited(_progress.animateBack(0, curve: Curves.easeOutCubic));
    }
  }

  void _back() {
    if (ModalRoute.isCurrentOf(context) == false) return;
    Tooltip.dismissAllToolTips();
    final pop = widget.onBack;
    if (pop != null) {
      pop();
    } else {
      // 让路由上的 PopScope 处理未保存的修改。
      unawaited(Navigator.of(context).maybePop());
    }
  }

  void _end(DragEndDetails details) {
    final speed = details.primaryVelocity ?? 0;
    final accept =
        speed >= 0 &&
        (_progress.value >= 1 || (speed >= 720 && _progress.value > .32));
    _reset();
    if (accept) _back();
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = context.reduceMotion;
    final distance = (MediaQuery.sizeOf(context).width * .1).clamp(64.0, 104.0);
    return Listener(
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse &&
            event.buttons == kBackMouseButton) {
          _back();
        }
      },
      child: RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        excludeFromSemantics: true,
        gestures: {
          _EdgeDrag: GestureRecognizerFactoryWithHandlers<_EdgeDrag>(
            _EdgeDrag.new,
            (drag) => drag
              ..dragStartBehavior = DragStartBehavior.down
              ..onStart = (_) {
                _progress.value = 0;
              }
              ..onUpdate = (event) {
                _progress.value += event.delta.dx / distance;
              }
              ..onCancel = _reset
              ..onEnd = _end,
          ),
        },
        child: AnimatedBuilder(
          animation: _progress,
          child: widget.child,
          builder: (context, child) {
            final value = _progress.value;
            return Stack(
              fit: StackFit.passthrough,
              children: [
                Transform.translate(
                  offset: Offset(reduce ? 0 : 18 * value, 0),
                  child: child,
                ),
                if (value > 0)
                  Positioned(
                    left: reduce ? 14 : 42 * value - 28,
                    top: 0,
                    bottom: 0,
                    child: IgnorePointer(
                      child: Center(
                        child: Opacity(
                          opacity: value,
                          child: CircleAvatar(
                            key: const Key('drag-back-indicator'),
                            backgroundColor: value >= 1
                                ? context.colors.primary
                                : context.colors.secondaryContainer,
                            foregroundColor: value >= 1
                                ? context.colors.onPrimary
                                : context.colors.onSecondaryContainer,
                            child: const Icon(Icons.arrow_back_rounded),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _EdgeDrag extends HorizontalDragGestureRecognizer {
  _EdgeDrag() : super(supportedDevices: const {PointerDeviceKind.mouse});

  @override
  bool isPointerAllowed(PointerEvent event) =>
      (event.localPosition.dx <= 44 || event.localPosition.dy <= 64) &&
      event.buttons == kPrimaryMouseButton &&
      super.isPointerAllowed(event);
}
