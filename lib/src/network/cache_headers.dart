import 'package:dio/dio.dart';

/// 只缓存适配器能可靠区分的响应变体。Accept 和编码由客户端统一管理。
final class CacheHeaders {
  CacheHeaders(Headers headers)
    : _directives = _parse(headers['cache-control'] ?? const []),
      _vary = _tokens(headers['vary'] ?? const []).toSet(),
      etag = _single(headers, 'etag'),
      age = _age(headers);

  final Map<String, String> _directives;
  final Set<String> _vary;
  final String? etag;
  final Duration age;

  // 不从多个冲突值中猜测校验器或缓存年龄，交由适配器报告无效响应。
  static String? _single(Headers headers, String name) {
    final values = headers[name];
    if (values == null) return null;
    if (values.length != 1) throw const FormatException('响应头不唯一');
    return values.single;
  }

  static Duration _age(Headers headers) {
    final value = _single(headers, 'age');
    if (value == null) return Duration.zero;
    return seconds(value) ?? (throw const FormatException('缓存年龄无效'));
  }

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

  // GitHub Raw also varies on credentials. Only the separate anonymous file
  // downloader can use this exception. The document cache keeps its policy.
  bool get anonymousFileStorable =>
      !_directives.containsKey('no-store') &&
      _vary.every(
        const {'authorization', 'accept-encoding', 'accept', 'origin'}.contains,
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
      final key = parts.first.trim();
      if (result.containsKey(key) &&
          (key == 'max-age' || key == 'stale-if-error')) {
        result['no-cache'] = '';
      }
      result[key] = parts.length == 2
          ? parts.last.trim().replaceAll('"', '')
          : '';
    }
    return result;
  }

  static Duration? seconds(String? text) {
    if (text == null || !RegExp(r'^[0-9]+$').hasMatch(text)) return null;
    final value = int.tryParse(text);
    if (value == null || value < 0) return null;
    return Duration(seconds: value.clamp(0, 2147483647));
  }
}
