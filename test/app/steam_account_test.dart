import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/app/steam_account.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dev.semorai.luma/steam');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  test('只请求当前 Steam 数字账号，退出登录和不可用时返回空', () async {
    int? value = 123;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'activeAccount');
      expect(call.arguments, isNull);
      return value;
    });
    expect(await detectSteamAccount(), 123);
    value = 0;
    expect(await detectSteamAccount(), isNull);
    value = null;
    expect(await detectSteamAccount(), isNull);
    value = 0xffffffff;
    expect(await detectSteamAccount(), value);
    messenger.setMockMethodCallHandler(channel, null);
    expect(await detectSteamAccount(), isNull);
  });
}
