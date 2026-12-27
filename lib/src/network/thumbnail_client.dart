import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:luma/foundation.dart';
import 'package:win_http/win_http.dart';

/// 只接受游戏素材、段位徽章和公开 Steam 头像，禁止重定向到其他来源。
final class ThumbnailClient implements DocumentClient {
  ThumbnailClient(this.json, {http.Client? images})
    : _images =
          images ??
          IOClient(
            HttpClient()
              ..maxConnectionsPerHost = 4
              ..connectionTimeout = const Duration(seconds: 8),
          ),
      _nativeAvatars = Platform.isWindows && images == null;
  final DocumentClient json;
  final http.Client _images;
  final bool _nativeAvatars;
  http.Client? _steam;
  static const _version = String.fromEnvironment(
    'FLUTTER_BUILD_NAME',
    defaultValue: 'dev',
  );
  static const _max = 1024 * 1024;
  static const streetMap =
      'https://assets-bucket.deadlock-api.com/assets-api-res/images/maps/minimap_midtown_mid.png';

  void close() {
    _images.close();
    _steam?.close();
  }

  /// Steam 头像优先使用 Windows 系统网络设置。其他平台共用常规图片连接池。
  http.Client _avatarClient() => _steam ??= WinHttpClient.fromConfiguration(
    const WinHttpClientConfiguration(
      userAgent: 'DeadlockAtlas/$_version',
      resolveTimeout: Duration(seconds: 5),
      connectTimeout: Duration(seconds: 6),
      sendTimeout: Duration(seconds: 6),
      receiveTimeout: Duration(seconds: 10),
      maxConnectionsPerServer: 4,
    ),
  );

  @override
  Future<DocumentResponse> fetch(
    PublicResource resource, {
    String? etag,
  }) async {
    final uri = resource.uri;
    final api = uri.host == 'api.deadlock-api.com' && !uri.hasPort;
    final medal =
        api &&
        uri.query == 'format=webp' &&
        RegExp(r'^/v1/assets/ranks/(?:[1-9]|1[01])/[1-6]/image$')
            .hasMatch(uri.path);
    final avatar =
        uri.host == 'avatars.steamstatic.com' &&
        !uri.hasPort &&
        !uri.hasQuery &&
        RegExp(r'^/[a-fA-F0-9]{40}_medium\.jpg$').hasMatch(uri.path);
    final news =
        uri.host == 'store.steampowered.com' &&
        !uri.hasPort &&
        uri.path == '/events/ajaxgetpartnereventspageable/' &&
        (uri.query == 'appid=1422450&offset=0&count=50&l=schinese' ||
            uri.query == 'appid=1422450&offset=0&count=10&l=schinese');
    if (news || (api && !medal && !uri.path.endsWith('/image'))) {
      return json.fetch(resource, etag: etag);
    }
    if (!medal &&
        !avatar &&
        uri.toString() != streetMap &&
        (uri.host != 'assets-bucket.deadlock-api.com' ||
            uri.hasPort ||
            !uri.path.startsWith('/assets-api-res/images/') ||
            !uri.path.endsWith('.webp'))) {
      throw const ResourceFailure(FailureKind.restricted);
    }
    try {
      if (avatar && _nativeAvatars) {
        try {
          return await _download(
            _avatarClient(),
            uri,
            avatar: true,
            etag: etag,
          );
        } on WinHttpException {
          // 系统服务不可用时尝试标准 HTTPS 连接。HTTP 错误直接交回上层。
        } on http.ClientException {
          // 仅传输异常可以切换连接池。
        }
      }
      return await _download(_images, uri, avatar: avatar, etag: etag);
    } on IOException {
      throw _offline;
    } on http.ClientException {
      throw _offline;
    } on TimeoutException {
      throw _offline;
    }
  }

  static const _offline = ResourceFailure(
    FailureKind.offline,
    retryAfter: Duration(seconds: 20),
  );

  bool _validStreetMap(Uint8List result) {
    if (result.length < 24) return false;
    final bytes = ByteData.sublistView(result);
    final size = bytes.getUint32(16);
    return bytes.getUint32(0) == 0x89504e47 &&
        bytes.getUint32(4) == 0x0d0a1a0a &&
        bytes.getUint32(12) == 0x49484452 &&
        size > 0 &&
        size <= 4096 &&
        bytes.getUint32(20) == size;
  }

  Future<DocumentResponse> _download(
    http.Client client,
    Uri uri, {
    required bool avatar,
    String? etag,
  }) async {
    final request = http.Request('GET', uri)..followRedirects = false;
    if (etag != null) request.headers['If-None-Match'] = etag;
    final response = await client
        .send(request)
        .timeout(const Duration(seconds: 14));
    final tag = response.headers['etag'];
    final cacheControl = response.headers['cache-control']?.toLowerCase() ?? '';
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
      await response.stream.drain<void>();
      return DocumentResponse.notModified(
        lifetime: lifetime,
        etag: tag,
        storable: storable,
      );
    }
    if (response.statusCode != 200 || (response.contentLength ?? 0) > _max) {
      final seconds = int.tryParse(response.headers['retry-after'] ?? '');
      await response.stream.listen(null).cancel();
      throw ResourceFailure(
        FailureKind.unavailable,
        status: response.statusCode,
        retryAfter: Duration(
          seconds: seconds != null && seconds > 0 ? seconds : 60,
        ),
      );
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 12),
    )) {
      if (bytes.length + chunk.length > _max) {
        throw const ResourceFailure(
          FailureKind.invalid,
          retryAfter: Duration(minutes: 5),
        );
      }
      bytes.add(chunk);
    }
    final result = bytes.takeBytes();
    final valid =
        result.length >= 12 &&
        (avatar
            ? result[0] == 0xff && result[1] == 0xd8 && result[2] == 0xff
            : uri.toString() == streetMap
            ? _validStreetMap(result)
            : ascii.decode(result.sublist(0, 4), allowInvalid: true) ==
                      'RIFF' &&
                  ascii.decode(result.sublist(8, 12), allowInvalid: true) ==
                      'WEBP');
    if (!valid) {
      throw const ResourceFailure(
        FailureKind.invalid,
        retryAfter: Duration(minutes: 5),
      );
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
  }
}
