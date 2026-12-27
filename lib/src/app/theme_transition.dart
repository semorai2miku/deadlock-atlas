import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoTheme;
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Change the real palette once. Only the previous visible frame fades out.
/// The temporary GPU image never leaves the process.
class ThemeTransition extends StatefulWidget {
  const ThemeTransition({
    required this.brightness,
    required this.enabled,
    required this.child,
    super.key,
  });

  final Brightness brightness;
  final bool enabled;
  final Widget child;

  @override
  State<ThemeTransition> createState() => _ThemeTransitionState();
}

class _ThemeTransitionState extends State<ThemeTransition>
    with SingleTickerProviderStateMixin {
  final _surface = GlobalKey();
  late final _fade =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 195),
      )..addStatusListener((value) {
        if (value == AnimationStatus.completed && _frame != null) {
          setState(_release);
        }
      });
  late final _opacity = _fade
      .drive(CurveTween(curve: Curves.easeInOutCubic))
      .drive(Tween<double>(begin: 1, end: 0));
  ui.Image? _frame;
  Size? _size;
  double _ratio = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    if (_size != size || _ratio != ratio) _release();
    _size = size;
    _ratio = ratio;
  }

  @override
  void didUpdateWidget(ThemeTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      _release();
    } else if (oldWidget.enabled && widget.brightness != oldWidget.brightness) {
      final next = _capture();
      _release();
      if (next == null) return;
      _frame = next;
      _fade.forward(from: 0);
    }
  }

  ui.Image? _capture() {
    final layer = _surface.currentContext?.findRenderObject();
    if (layer is! RenderRepaintBoundary ||
        !layer.attached ||
        !layer.hasSize ||
        layer.size.isEmpty ||
        layer.size != _size) {
      return null;
    }
    var dirty = false;
    assert(() {
      dirty = layer.debugNeedsPaint;
      return true;
    }());
    if (dirty) return null;
    // Cap a single frame at roughly 10 MiB even on a 4K display.
    final ratio = math.min(
      _ratio,
      math.sqrt(2500000 / layer.size.width / layer.size.height),
    );
    try {
      return layer.toImageSync(pixelRatio: ratio);
    } on Object {
      // A surface can disappear during a display change. Keep the new theme.
      return null;
    }
  }

  void _release() {
    if (_frame == null) return;
    _fade.stop();
    _frame!.dispose();
    _frame = null;
  }

  @override
  void dispose() {
    _release();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    key: _surface,
    child: Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_frame case final frame?)
          IgnorePointer(
            child: FadeTransition(
              key: const Key('theme-fade'),
              opacity: _opacity,
              child: RawImage(image: frame, fit: BoxFit.fill),
            ),
          ),
      ],
    ),
  );
}

/// Hidden retained pages adopt the current theme once, when selected again.
class PageTheme extends StatefulWidget {
  const PageTheme({required this.active, required this.child, super.key});
  final bool active;
  final Widget child;

  @override
  State<PageTheme> createState() => _PageThemeState();
}

class _PageThemeState extends State<PageTheme> {
  ThemeData? _data;

  @override
  Widget build(BuildContext context) {
    if (_data == null || widget.active) _data = Theme.of(context);
    // Theme.of also listens to the nearest Cupertino theme. Keep all three
    // inherited palettes in sync, including selection colors used by Text.
    final data = _data!;
    return CupertinoTheme(
      data: MaterialBasedCupertinoThemeData(materialTheme: data),
      child: DefaultSelectionStyle(
        selectionColor:
            data.textSelectionTheme.selectionColor ??
            data.colorScheme.primary.withValues(alpha: .4),
        cursorColor:
            data.textSelectionTheme.cursorColor ?? data.colorScheme.primary,
        child: Theme(
          data: data,
          child: DefaultTextStyle(
            style: data.textTheme.bodyMedium!,
            child: _PageMetrics(active: widget.active, child: widget.child),
          ),
        ),
      ),
    );
  }
}

/// An offstage page already retains its layout constraints. Keep size-dependent
/// widgets on that same viewport until the page becomes visible again.
class _PageMetrics extends StatefulWidget {
  const _PageMetrics({required this.active, required this.child});
  final bool active;
  final Widget child;

  @override
  State<_PageMetrics> createState() => _PageMetricsState();
}

class _PageMetricsState extends State<_PageMetrics> {
  MediaQueryData? _last;

  @override
  Widget build(BuildContext context) {
    if (widget.active || _last == null) _last = MediaQuery.of(context);
    return MediaQuery(data: _last!, child: widget.child);
  }
}
