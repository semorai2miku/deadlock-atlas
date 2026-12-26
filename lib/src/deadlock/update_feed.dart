import 'dart:convert';
import 'dart:isolate';

import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/updates.dart';
import 'package:luma/src/deadlock/json_fields.dart';
import 'package:luma/src/deadlock/updates_codec.dart';

/// 公告由独立资料库保存。请求经过 GameDocuments 的来源检查和裁减，
/// 直接交给归档服务，避免再往普通 HTTP 缓存写一份相同正文。
final class UpdateFeed {
  UpdateFeed(this.client, {this.legacy});
  final ResourceCache? legacy;
  final DocumentClient client;

  static PublicResource index(bool chinese) => PublicResource(
    chinese
        ? Uri.https('api.bilibili.com', '/x/article/list/web/articles', {
            'id': '881299',
          })
        : Uri.https('api.deadlock-api.com', '/v2/patches'),
    language: chinese ? 'zh-CN' : 'en',
  );
  static PublicResource article(int id) => PublicResource(
    Uri.https('api.bilibili.com', '/x/article/view', {'id': '$id'}),
    language: 'zh-CN',
  );

  static String text(Object? json, int id) {
    final row = fields(json);
    if (row['id'] != id || row['text'] is! String) {
      throw const FormatException('文章编号不匹配');
    }
    return row['text'] as String;
  }

  /// 首次升级时尝试导入 0.3 已校验的公开日志，只读旧缓存，不产生额外网络请求。
  Future<List<GameUpdate>> importPrevious() async {
    final cache = legacy;
    if (cache == null) return const [];
    final saved = <GameUpdate>[];
    for (final chinese in [false, true]) {
      final cached = await cache.read(index(chinese));
      if (cached == null) continue;
      List<GameUpdate> entries;
      try {
        entries = updatesFrom(jsonDecode(cached.body));
      } on FormatException {
        continue;
      }
      for (final entry in entries) {
        final id = entry.articleId;
        if (entry.chinese && id != null && entry.link.path == '/read/cv$id') {
          final doc = await cache.read(article(id));
          if (doc != null) {
            try {
              saved.add(entry.withArticle(text(jsonDecode(doc.body), id)));
              continue;
            } on FormatException {
              // 旧正文无效时仍可以导入摘要。
            }
          }
        }
        saved.add(entry);
      }
    }
    return saved;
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

  Future<List<GameUpdate>> list({required bool chinese}) =>
      _read(index(chinese), updatesFrom);

  Future<String> body(int id) => _read(article(id), (v) => text(v, id));
}
