import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Windows 宿主复用绘制区域。导航层、弹窗和命中测试始终使用真实客户区。
class WindowsViewport extends StatefulWidget {
  const WindowsViewport({
    required this.child,
    required this.background,
    required this.disableAnimations,
    super.key,
  });
  final Widget child;
  final Color background;
  final bool disableAnimations;

  @override
  State<WindowsViewport> createState() => _WindowsViewportState();
}

class _WindowsViewportState extends State<WindowsViewport> {
  static const _host = OptionalMethodChannel('dev.semorai.luma/viewport');
  final _supported = !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
  Size? _visiblePixels;

  @override
  void initState() {
    super.initState();
    if (!_supported) return;
    _host.setMethodCallHandler(_receive);
    unawaited(_host.invokeMethod<void>('listen', true));
  }

  Future<void> _receive(MethodCall call) async {
    if (call.method != 'size' || !mounted) return;
    final pixels = switch (call.arguments) {
      [final int w, final int h] when w > 0 && h > 0 => Size(
        w.toDouble(),
        h.toDouble(),
      ),
      _ => null,
    };
    if (_visiblePixels != pixels) setState(() => _visiblePixels = pixels);
  }

  @override
  void dispose() {
    if (_supported) {
      _host.setMethodCallHandler(null);
      unawaited(_host.invokeMethod<void>('listen', false));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final physical = _visiblePixels;
    // 跨屏时窗口消息和 DPI 可能相隔一帧，宿主完成扩容前不越出当前表面。
    final size = physical == null
        ? media.size
        : BoxConstraints.loose(media.size)
              .constrain(physical / media.devicePixelRatio);
    // 扩大父窗口到下一帧布局期间，刚露出的预留区域保持当前主题的底色。
    return ColoredBox(
      color: widget.background,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(
          size: size,
          child: MediaQuery(
            data: media.copyWith(
              size: size,
              disableAnimations: widget.disableAnimations,
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
