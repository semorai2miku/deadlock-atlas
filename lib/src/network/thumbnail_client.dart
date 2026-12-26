import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:luma/foundation.dart';

/// 只接受游戏资料域名下的小图。图片共用数据库的容量限制、合并请求和清理入口。
final class ThumbnailClient implements DocumentClient {
  ThumbnailClient(this.json);
  final DocumentClient json;
  final _http = HttpClient()
    ..maxConnectionsPerHost = 4
    ..connectionTimeout = const Duration(seconds: 8);
  static const _max = 1024 * 1024;

  void close() => _http.close(force: true);

  @override
  Future<DocumentResponse> fetch(
    PublicResource resource, {
    String? etag,
  }) async {
    final uri = resource.uri;
    if (uri.host == 'api.deadlock-api.com') {
      return json.fetch(resource, etag: etag);
    }
    if (uri.host != 'assets-bucket.deadlock-api.com' ||
        uri.hasPort ||
        !uri.path.startsWith('/assets-api-res/images/') ||
        !uri.path.endsWith('.webp')) {
      throw const ResourceFailure(FailureKind.restricted);
    }
    try {
      final req = await _http.getUrl(uri);
      req.followRedirects = false;
      if (etag != null) req.headers.set('If-None-Match', etag);
      final response = await req.close().timeout(const Duration(seconds: 12));
      final tag = response.headers.value('etag');
      final cacheControl =
          response.headers.value('cache-control')?.toLowerCase() ?? '';
      final age = int.tryParse(
        RegExp(r'\bmax-age=(\d+)').firstMatch(cacheControl)?[1] ?? '',
      );
      final lifetime = Duration(
        seconds: cacheControl.contains('no-cache')
            ? 0
            : (age ?? 86400).clamp(0, 604800),
      );
      final storable = !cacheControl.contains('no-store');
      if (response.statusCode == 304 && etag != null) {
        await response.drain<void>();
        return DocumentResponse.notModified(
          lifetime: lifetime,
          etag: tag,
          storable: storable,
        );
      }
      if (response.statusCode != 200 || response.contentLength > _max) {
        await response.listen(null).cancel();
        throw ResourceFailure(
          FailureKind.unavailable,
          status: response.statusCode,
        );
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 12))) {
        if (bytes.length + chunk.length > _max) {
          throw const ResourceFailure(FailureKind.invalid);
        }
        bytes.add(chunk);
      }
      final result = bytes.takeBytes();
      if (result.length < 12 ||
          ascii.decode(result.sublist(0, 4), allowInvalid: true) != 'RIFF' ||
          ascii.decode(result.sublist(8, 12), allowInvalid: true) != 'WEBP') {
        throw const ResourceFailure(FailureKind.invalid);
      }
      return DocumentResponse.modified(
        jsonEncode(base64Encode(result)),
        lifetime: lifetime,
        etag: tag,
        storable: storable,
        staleIfError:
            cacheControl.contains('must-revalidate') ||
                cacheControl.contains('no-cache')
            ? Duration.zero
            : const Duration(days: 7),
      );
    } on IOException {
      throw const ResourceFailure(FailureKind.offline);
    } on TimeoutException {
      throw const ResourceFailure(FailureKind.offline);
    }
  }
}
