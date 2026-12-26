import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:luma/src/appearance/appearance.dart';

/// 桌面能力只在 Windows 宿主中启用。其他平台仍能使用固定主题色。
final class WindowsDesktop extends ValueNotifier<int> {
  WindowsDesktop() : super(Appearance.fallbackColor) {
    if (!supported) return;
    _channel.setMethodCallHandler(_receive);
    unawaited(_readAccent());
  }

  static const _channel = OptionalMethodChannel('dev.semorai.luma/desktop');
  final supported = !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
  bool _closed = false;
  bool _receivedChange = false;

  Future<void> _readAccent() async {
    final color = await _channel.invokeMethod<int>('accent');
    if (!_receivedChange) _setColor(color);
  }

  Future<void> _receive(MethodCall call) async {
    if (call.method == 'accentChanged') {
      _receivedChange = true;
      _setColor(call.arguments);
    }
  }

  void _setColor(Object? color) {
    if (!_closed &&
        color is int &&
        color >= 0xFF000000 &&
        color <= 0xFFFFFFFF) {
      value = color;
    }
  }

  void configure(MinimizeTarget? target) {
    if (supported) {
      unawaited(
        _channel.invokeMethod<void>('closeAction', target?.name ?? 'exit'),
      );
    }
  }

  void quit() {
    if (supported) unawaited(_channel.invokeMethod<void>('quit'));
  }

  @override
  void dispose() {
    _closed = true;
    if (supported) _channel.setMethodCallHandler(null);
    super.dispose();
  }
}
