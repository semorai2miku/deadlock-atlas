import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/network/cache_headers.dart';

/// 使用单独的公开资源连接池，不能复用带登录态的客户端。
final class DioDocumentClient implements DocumentClient {
  DioDocumentClient({HttpClientAdapter? adapter})
    : _dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 20),
          responseType: ResponseType.plain,
          followRedirects: false,
          validateStatus: (code) => code != null,
        ),
      ) {
    if (adapter != null) _dio.httpClientAdapter = adapter;
  }

  final Dio _dio;

  void close() => _dio.close(force: true);

  /// Inspect a public redirect without navigating to or executing its target.
  Future<Uri?> redirect(PublicResource resource) async {
    try {
      final result = await _dio.headUri<String>(
        resource.uri,
        options: Options(receiveTimeout: resource.receiveTimeout),
      );
      if (!const {301, 302, 303, 307, 308}.contains(result.statusCode)) {
        throw _failure(result.statusCode, result.headers);
      }
      final location = result.headers.value('location');
      return location == null ? null : Uri.tryParse(location);
    } on DioException {
      throw const ResourceFailure(FailureKind.offline);
    }
  }

  /// Files are decoded and parsed by the importer, outside the UI isolate.
  /// Enforce the limit while receiving, even for chunked or compressed bodies.
  Future<DocumentResponse> publicFile(
    PublicResource resource, {
    required int maxBytes,
    String? etag,
  }) async {
    final token = CancelToken();
    try {
      final result = await _dio.getUri<ResponseBody>(
        resource.uri,
        cancelToken: token,
        options: Options(
          responseType: ResponseType.stream,
          headers: {'if-none-match': ?etag},
          receiveTimeout: resource.receiveTimeout,
        ),
      );
      final status = result.statusCode;
      if (status != 200 && status != 304) {
        throw _failure(status, result.headers);
      }
      final headers = CacheHeaders(result.headers);
      if (!headers.anonymousFileStorable) {
        throw const ResourceFailure(FailureKind.restricted);
      }
      if (status == 304) {
        if (etag == null) throw const ResourceFailure(FailureKind.invalid);
        return DocumentResponse.notModified(etag: headers.etag ?? etag);
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in result.data!.stream) {
        if (bytes.length + chunk.length > maxBytes) {
          throw const ResourceFailure(FailureKind.invalid);
        }
        bytes.add(chunk);
      }
      if (bytes.isEmpty) throw const ResourceFailure(FailureKind.invalid);
      final data = bytes.takeBytes();
      final text = await Isolate.run(() => utf8.decode(data));
      return DocumentResponse.modified(text, etag: headers.etag);
    } on FormatException {
      throw const ResourceFailure(FailureKind.invalid);
    } on DioException {
      throw const ResourceFailure(FailureKind.offline);
    } finally {
      token.cancel();
    }
  }

  @override
  Future<DocumentResponse> fetch(
    PublicResource resource, {
    String? etag,
  }) async {
    try {
      final query = resource.graphQuery;
      final response = await _dio.requestUri<String>(
        resource.uri,
        data: query == null ? null : {'query': query},
        options: Options(
          method: query == null ? 'GET' : 'POST',
          contentType: query == null ? null : Headers.jsonContentType,
          receiveTimeout: resource.receiveTimeout,
          headers: {
            'accept': 'application/json',
            if (resource.language.isNotEmpty)
              'accept-language': resource.language,
            'if-none-match': ?etag,
          },
        ),
      );
      final status = response.statusCode;
      if (status != 200 && status != 304) {
        throw _failure(status, response.headers);
      }

      final headers = CacheHeaders(response.headers);
      if (status == 304) {
        if (etag == null) throw const ResourceFailure(FailureKind.invalid);
        return DocumentResponse.notModified(
          etag: headers.etag,
          age: headers.age,
          lifetime: headers.lifetime,
          storable: headers.storable,
          staleIfError: headers.staleIfError,
        );
      }

      final text = response.data;
      if (text == null || text.isEmpty) {
        throw const ResourceFailure(FailureKind.invalid);
      }
      // 错误页或被截断的正文不可覆盖上一次成功的快照。
      if (text.length > 128 * 1024) {
        await Isolate.run(() => _validateJson(text));
      } else {
        _validateJson(text);
      }
      return DocumentResponse.modified(
        text,
        etag: headers.etag,
        age: headers.age,
        lifetime: headers.lifetime,
        storable: headers.storable,
        staleIfError: headers.staleIfError,
      );
    } on FormatException {
      throw const ResourceFailure(FailureKind.invalid);
    } on DioException catch (error) {
      if (error.type == DioExceptionType.badCertificate) {
        throw const ResourceFailure(FailureKind.restricted);
      }
      throw const ResourceFailure(FailureKind.offline);
    }
  }

  static void _validateJson(String text) {
    jsonDecode(text);
  }

  static ResourceFailure _failure(int? status, Headers headers) {
    final kind = switch (status ?? 0) {
      401 || 403 || 410 => FailureKind.restricted,
      429 => FailureKind.throttled,
      408 || >= 500 => FailureKind.unavailable,
      _ => FailureKind.invalid,
    };
    return ResourceFailure(
      kind,
      status: status,
      retryAfter: status == 429 || status == 503
          ? _retryAfter(headers['retry-after'])
          : null,
    );
  }

  static Duration? _retryAfter(List<String>? values) {
    if (values == null) return null;
    Duration? longest;
    for (final value in values) {
      final delay = _parseDelay(value);
      if (delay != null && (longest == null || delay > longest)) {
        longest = delay;
      }
    }
    return longest;
  }

  static Duration? _parseDelay(String value) {
    final delay = CacheHeaders.seconds(value);
    if (delay != null) return delay;
    try {
      final remaining = HttpDate.parse(value)
          .difference(DateTime.now().toUtc());
      return remaining.isNegative ? Duration.zero : remaining;
    } on HttpException {
      return null;
    }
  }
}
