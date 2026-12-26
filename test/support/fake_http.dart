import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// 走过真实的 Dio 拦截器、请求头和响应解码，但绝不访问外部地址。
final class ScriptedHttp implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final replies = <FutureOr<ResponseBody>>[];

  void next(
    int code, {
    String body = '',
    Map<String, String> headers = const {},
  }) {
    replies.add(
      ResponseBody.fromString(
        body,
        code,
        headers: {
          for (final entry in headers.entries) entry.key: [entry.value],
        },
      ),
    );
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (replies.isEmpty) throw StateError('Unexpected HTTP request');
    return replies.removeAt(0);
  }

  @override
  void close({bool force = false}) {}
}
