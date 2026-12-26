import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// 只允许测量入口在本进程的隐藏窗口上测试系统最大化。Windows 要求
/// DWMWA_CLOAK 由窗口所有者设置，辅助进程只读回状态再发起操作。
void keepProbeHidden() {
  final user = DynamicLibrary.open('user32.dll');
  final find = user
      .lookupFunction<
        IntPtr Function(IntPtr, IntPtr, Pointer<Utf16>, Pointer<Utf16>),
        int Function(int, int, Pointer<Utf16>, Pointer<Utf16>)
      >('FindWindowExW');
  final owner = user
      .lookupFunction<
        Uint32 Function(IntPtr, Pointer<Uint32>),
        int Function(int, Pointer<Uint32>)
      >('GetWindowThreadProcessId');
  final visible = user
      .lookupFunction<Int32 Function(IntPtr), int Function(int)>(
        'IsWindowVisible',
      );
  final cloak = DynamicLibrary.open('dwmapi.dll')
      .lookupFunction<
        Int32 Function(IntPtr, Uint32, Pointer<Uint32>, Uint32),
        int Function(int, int, Pointer<Uint32>, int)
      >('DwmSetWindowAttribute');
  using((arena) {
    final name = 'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16(allocator: arena);
    final process = arena<Uint32>();
    var window = 0;
    while ((window = find(0, window, name, nullptr)) != 0) {
      if (owner(window, process) == 0 || process.value != pid) continue;
      if (visible(window) != 0) {
        throw StateError('Expected a hidden test window');
      }
      final enabled = arena<Uint32>()..value = 1;
      final status = cloak(window, 13, enabled, sizeOf<Uint32>());
      if (status != 0) throw StateError('DWMWA_CLOAK failed: $status');
      return;
    }
    throw StateError('No test window found');
  });
}
