import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:luma/src/appearance/appearance.dart';

typedef CaptionState = ({bool pinned, bool maximized, bool hoverMax});

/// 桌面能力只在 Windows 宿主中启用。其他平台仍能使用固定主题色。
final class WindowsDesktop extends ValueNotifier<int> {
  WindowsDesktop() : super(Appearance.fallbackColor) {
    if (!supported) return;
    _channel.setMethodCallHandler(_receive);
    unawaited(_readAccent());
    unawaited(_channel.invokeMethod<void>('enableCaption'));
  }

  static const _channel = OptionalMethodChannel('dev.semorai.luma/desktop');
  static bool get available =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
  final supported = available;

  static Future<AppLanguage?> installLanguage() async {
    if (!available) return null;
    final code = await _channel.invokeMethod<String>('installLanguage');
    return AppLanguage.values.asNameMap()[code];
  }

  static bool get installed =>
      available &&
      File.fromUri(
        File(Platform.resolvedExecutable).parent.uri.resolve('Uninstall.exe'),
      ).existsSync();

  static Future<bool> startUpdate(File file, Uri origin, String digest) async =>
      installed &&
      (await _channel.invokeMethod<bool>('installUpdate', [
            file.path,
            origin.toString(),
            digest,
          ]) ??
          false);

  static Future<bool> copyImage(ui.Image image) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return false;
    return await _channel.invokeMethod<bool>('copyImage', [
          image.width,
          image.height,
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        ]) ??
        false;
  }

  Future<bool> Function(int, {required bool removal})? onMaintenance;
  void Function(int)? onWithdraw;
  bool _closed = false;
  bool _receivedChange = false;
  final caption = ValueNotifier<CaptionState>((
    pinned: false,
    maximized: false,
    hoverMax: false,
  ));

  Future<void> _readAccent() async {
    final color = await _channel.invokeMethod<int>('accent');
    if (!_receivedChange) _setColor(color);
  }

  Future<void> _receive(MethodCall call) async {
    if (_closed) return;
    if (call.method == 'withdrawMaintenance' && call.arguments is int) {
      onWithdraw?.call(call.arguments as int);
    }
    final removal = call.method == 'prepareRemoval';
    if ((call.method == 'prepareMaintenance' || removal) &&
        call.arguments is int) {
      final id = call.arguments as int;
      var approved = false;
      try {
        approved = await onMaintenance?.call(id, removal: removal) ?? false;
      } finally {
        if (!_closed) {
          await _channel.invokeMethod<void>(
            approved ? 'maintenanceReady' : 'maintenanceRefused',
            id,
          );
        }
      }
      return;
    }
    if (call.method == 'captionChanged') {
      if (call.arguments case [
        final bool pinned,
        final bool maximized,
        final bool hoverMax,
      ]) {
        caption.value = (
          pinned: pinned,
          maximized: maximized,
          hoverMax: hoverMax,
        );
      }
    }
    if (call.method == 'accentChanged') {
      _receivedChange = true;
      _setColor(call.arguments);
    }
  }

  void _action(String method) {
    if (supported && !_closed) unawaited(_channel.invokeMethod<void>(method));
  }

  Future<void> restore() async {
    if (supported && !_closed) await _channel.invokeMethod<void>('restore');
  }

  void togglePin() => _action('togglePin');
  void toggleMaximize() => _action('toggleMaximize');
  void minimize() => _action('minimize');
  void closeWindow() => _action('closeWindow');

  void _setColor(Object? color) {
    if (!_closed &&
        color is int &&
        color >= 0xFF000000 &&
        color <= 0xFFFFFFFF) {
      value = color;
    }
  }

  void setLanguage(AppLanguage language) {
    if (supported) {
      unawaited(_channel.invokeMethod<void>('language', language.name));
    }
  }

  void configure(bool minimizeOnClose) {
    if (supported) {
      unawaited(
        _channel.invokeMethod<void>(
          'closeAction',
          minimizeOnClose ? 'tray' : 'exit',
        ),
      );
    }
  }

  @override
  void dispose() {
    _closed = true;
    caption.dispose();
    if (supported) _channel.setMethodCallHandler(null);
    super.dispose();
  }
}
