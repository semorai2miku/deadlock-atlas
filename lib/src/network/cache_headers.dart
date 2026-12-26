import 'package:dio/dio.dart';

/// 只缓存适配器能可靠区分的响应变体。Accept 和编码由客户端统一管理。
final class CacheHeaders {
  CacheHeaders(Headers headers)
    : _directives = _parse(headers['cache-control'] ?? const []),
      _vary = _tokens(headers['vary'] ?? const []).toSet(),
      etag = headers.value('etag'),
      age = seconds(headers.value('age')) ?? Duration.zero;

  final Map<String, String> _directives;
  final Set<String> _vary;
  final String? etag;
  final Duration age;

  bool get storable =>
      !_directives.containsKey('no-store') &&
      _vary.every(
        const {
          'accept',
          'accept-encoding',
          'accept-language',
          'origin',
        }.contains,
      );

  Duration? get lifetime => _directives.containsKey('no-cache')
      ? Duration.zero
      : seconds(_directives['max-age']);

  Duration? get staleIfError {
    if (_directives.containsKey('must-revalidate') ||
        _directives.containsKey('no-cache')) {
      return Duration.zero;
    }
    return seconds(_directives['stale-if-error']);
  }

  static Iterable<String> _tokens(List<String> values) => values
      .expand((value) => value.split(','))
      .map((s) => s.trim().toLowerCase());

  static Map<String, String> _parse(List<String> values) {
    final result = <String, String>{};
    for (final token in _tokens(values)) {
      final parts = token.split('=');
      result[parts.first.trim()] = parts.length == 2
          ? parts.last.trim().replaceAll('"', '')
          : '';
    }
    return result;
  }

  static Duration? seconds(String? text) {
    final value = int.tryParse(text ?? '');
    if (value == null || value < 0) return null;
    return Duration(seconds: value.clamp(0, 2147483647));
  }
}
