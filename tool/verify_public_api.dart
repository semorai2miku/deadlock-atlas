// 手动联网验收。使用刚收录的公开对局，运行结束关闭内存库，不输出玩家资料。
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/network.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/query.dart';
import 'package:luma/storage.dart';

void main() {
  test('按公开比赛验证单局、战绩、英雄、装备、出装和中文图标', () async {
    final db = LumaDatabase(NativeDatabase.memory());
    final http = DioDocumentClient();
    final thumbnails = ThumbnailClient(GameDocuments(http));
    final cache = ResourceCache(DriftDocuments(db), thumbnails);
    final api = DeadlockApi(cache);
    addTearDown(() async {
      thumbnails.close();
      http.close();
      await db.close();
    });

    Future<T> read<T>(Query<T> query) async => (await query.open().last).value;
    final matches = await read(api.latest());
    expect(matches, isNotEmpty);
    final match = (await read(api.match(matches.first.id))).single;
    expect(match.players, isNotEmpty);
    expect(match.players.any((p) => p.damage != null), isTrue);
    final player = match.players.firstWhere((p) => p.account != null);
    final account = player.account!;
    final history = await read(api.history(account));
    expect(history.recent.length, lessThanOrEqualTo(20));
    expect((await api.history(account).open().first).refreshing, isFalse);
    final profile = api.name(account);
    await read(profile);
    final saved = await cache.read(profile.resource);
    if (saved != null) expect(saved.body, isNot(contains('"friends"')));
    expect((await read(api.rank(account))).tier, greaterThanOrEqualTo(0));
    final heroes = await read(api.heroes());
    expect(heroes[1]?.icon, isNotNull);
    await cache.load(PublicResource(Uri.parse(heroes[1]!.icon!)));
    if (const bool.fromEnvironment('ATLAS_PREVIEW_IMAGES')) {
      // 只给本地截图工具准备公开英雄小图。不要保存对局、玩家或个人资料。
      final data = <String, String>{};
      final catalog = api.heroes().resource;
      data[catalog.key] = (await cache.load(catalog)).document.body;
      final icons = heroes.values
          .map((v) => v.icon)
          .whereType<String>()
          .toList();
      for (var i = 0; i < icons.length; i += 4) {
        await Future.wait(
          icons.skip(i).take(4).map((url) async {
            final uri = PublicResource(Uri.parse(url));
            try {
              data[uri.key] = (await cache.load(uri)).document.body;
            } on ResourceFailure {
              // 实际应用同样允许个别图片缺失。
            }
          }),
        );
      }
      expect(data.length, greaterThan(12));
      await File('build/preview-icons.json').writeAsString(jsonEncode(data));
    }
    final catalog = await read(api.items());
    expect(catalog.shop, isNotEmpty);
    final guides = await read(api.builds(1));
    expect(guides, isNotEmpty);
    expect(
      guides.first.sections
          .expand((s) => s.items)
          .any(catalog.byId.containsKey),
      isTrue,
    );
  }, timeout: const Timeout(Duration(minutes: 3)));
}
