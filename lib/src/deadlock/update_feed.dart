import 'dart:convert';
import 'dart:isolate';

import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/updates.dart';
import 'package:luma/src/deadlock/updates_codec.dart';

/// 公告由独立资料库保存。请求经过 GameDocuments 的来源检查和裁减，
/// 直接交给归档服务，避免再往普通 HTTP 缓存写一份相同正文。
final class UpdateFeed {
  UpdateFeed(this.client, {this.legacy});
  final ResourceCache? legacy;
  final DocumentClient client;

  static PublicResource index(bool chinese, {bool recent = false}) =>
      PublicResource(
        chinese
            ? Uri.https(
                'store.steampowered.com',
                '/events/ajaxgetpartnereventspageable/',
                {
                  'appid': '1422450',
                  'offset': '0',
                  'count': recent ? '10' : '50',
                  'l': 'schinese',
                },
              )
            : Uri.https('api.deadlock-api.com', '/v2/patches'),
        language: chinese ? 'zh-CN' : 'en',
      );

  /// 只导入旧版已缓存的官方公告。旧专栏的存档留在原表，不再访问第三方文章。
  Future<List<GameUpdate>> importPrevious() async {
    final cached = await legacy?.read(index(false));
    if (cached == null) return const [];
    try {
      return updatesFrom(jsonDecode(cached.body));
    } on FormatException {
      return const [];
    }
  }

  final _retry = <String, DateTime>{};
  Future<T> _read<T>(PublicResource uri, T Function(Object?) decode) async {
    final path = uri.uri.path;
    final after = _retry[path];
    final now = DateTime.now();
    if (after != null && now.isBefore(after)) {
      throw ResourceFailure(
        FailureKind.throttled,
        retryAfter: after.difference(now),
      );
    }
    try {
      final reply = await client.fetch(uri);
      if (!reply.storable) throw const ResourceFailure(FailureKind.restricted);
      final body = reply.body;
      if (body == null) throw const ResourceFailure(FailureKind.invalid);
      if (body.length > 128 * 1024) {
        return await Isolate.run(() => decode(jsonDecode(body)));
      }
      return decode(jsonDecode(body));
    } on FormatException {
      throw const ResourceFailure(FailureKind.invalid);
    } on ResourceFailure catch (error) {
      if (error.retryAfter case final delay?) {
        _retry[path] = DateTime.now().add(delay);
      }
      rethrow;
    }
  }

  Future<List<GameUpdate>> list({required bool chinese, bool recent = false}) =>
      _read(index(chinese, recent: recent), updatesFrom);
}
