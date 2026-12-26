import 'package:flutter/services.dart';
import 'package:luma/src/atlas/matches.dart';

/// 只有用户在关联对话框中点击识别，才向桌面宿主请求当前账号。
Future<int?> detectSteamAccount() async {
  const host = MethodChannel('dev.semorai.luma/steam');
  try {
    final id = await host.invokeMethod<int>('activeAccount');
    return PlayerId.valid(id) ? id : null;
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}
