import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:luma/luma_ui.dart';
import 'package:luma/src/desk/mouse_back.dart';
import 'package:material_ui/material_ui.dart';

/// 和 Windows 关闭请求一起结束，最小化或系统暂停绘制时也不会阻止退出。
class AtlasWindowMotion extends StatefulWidget {
  const AtlasWindowMotion({
    required this.ready,
    required this.enabled,
    required this.child,
    super.key,
  });
  final bool ready;
  final bool enabled;
  final Widget child;

  @override
  State<AtlasWindowMotion> createState() => _AtlasWindowMotionState();
}

class _AtlasWindowMotionState extends State<AtlasWindowMotion>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 195),
    reverseDuration: const Duration(milliseconds: 125),
  );
  late final _motion = _controller.drive(
    CurveTween(curve: Curves.easeOutCubic),
  );
  late final AppLifecycleListener _listener;
  Future<AppExitResponse>? _closing;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(
      onInactive: Tooltip.dismissAllToolTips,
      onExitRequested: () => _closing ??= _exit(),
    );
    if (widget.ready) _show();
  }

  void _show() {
    if (widget.enabled) {
      unawaited(_controller.forward());
    } else {
      _controller.value = 1;
    }
  }

  @override
  void didUpdateWidget(AtlasWindowMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_closing != null) return;
    if (!oldWidget.ready && widget.ready) {
      _show();
    } else if (!widget.enabled && widget.ready) {
      _controller.value = 1;
    }
  }

  Future<AppExitResponse> _exit() async {
    if (widget.enabled &&
        _controller.value > 0 &&
        WidgetsBinding.instance.framesEnabled) {
      try {
        await _controller.reverse().orCancel.timeout(
          const Duration(milliseconds: 220),
        );
      } on TimeoutException {
        // 系统可能已暂停帧调度，按时交还关闭权。
      } on TickerCanceled {
        // 宿主已被销毁。
      }
    }
    return AppExitResponse.exit;
  }

  @override
  void dispose() {
    _listener.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.luma.canvas,
    child: FadeTransition(
      key: const Key('window-transition'),
      opacity: _motion,
      child: SlideTransition(
        position: _motion.drive(
          Tween(begin: const Offset(0, .009), end: Offset.zero),
        ),
        child: RepaintBoundary(child: widget.child),
      ),
    ),
  );
}

/// 只给进入的内容做轻微位移，不同时绘制两棵页面树。
class SectionTransition extends StatefulWidget {
  const SectionTransition({
    required this.selection,
    required this.child,
    super.key,
  });
  final Object selection;
  final Widget child;
  @override
  State<SectionTransition> createState() => _SectionTransitionState();
}

class _SectionTransitionState extends State<SectionTransition>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 155),
    value: 1,
  );
  late final _progress = _controller.drive(
    CurveTween(curve: Curves.easeOutCubic),
  );
  bool _instant = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _instant = context.reduceMotion;
    if (_instant && _controller.isAnimating) _controller.value = 1;
  }

  @override
  void didUpdateWidget(SectionTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selection != oldWidget.selection && !_instant) {
      unawaited(_controller.forward(from: 0));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _progress.drive(Tween(begin: .58, end: 1.0)),
    child: SlideTransition(
      position: _progress.drive(
        Tween(begin: const Offset(0, .012), end: Offset.zero),
      ),
      child: widget.child,
    ),
  );
}

void openDetail(BuildContext context, Widget screen) {
  Tooltip.dismissAllToolTips();
  final instant = context.reduceMotion;
  unawaited(
    Navigator.of(context).push<void>(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => MouseBack(child: screen),
        transitionDuration: instant
            ? Duration.zero
            : const Duration(milliseconds: 185),
        reverseTransitionDuration: instant
            ? Duration.zero
            : const Duration(milliseconds: 135),
        transitionsBuilder: (_, progress, _, child) {
          if (instant) return child;
          final curve = progress.drive(CurveTween(curve: Curves.easeOutCubic));
          return FadeTransition(
            opacity: curve,
            child: SlideTransition(
              position: curve.drive(
                Tween(begin: const Offset(.018, 0), end: Offset.zero),
              ),
              child: child,
            ),
          );
        },
      ),
    ),
  );
}
