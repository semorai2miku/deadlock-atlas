/// 仅用于无需认证的公开 JSON。保留原始查询串，避免破坏重复参数的顺序。
final class PublicResource {
  PublicResource(
    this.uri, {
    this.language = '',
    this.receiveTimeout,
    this.graphQuery,
  }) {
    if (uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      throw ArgumentError('需要不含凭据和片段的 HTTPS 地址');
    }
    if (!RegExp(r'^[a-zA-Z0-9-]*$').hasMatch(language)) {
      throw ArgumentError.value(language, 'language', '请使用单个语言标签');
    }
  }

  final Uri uri;
  final String language;
  final Duration? receiveTimeout;

  /// Only read-only GraphQL documents generated from validated public IDs.
  /// Different batches share the endpoint but never the response cache.
  final String? graphQuery;

  String get key =>
      graphQuery == null ? '$language|$uri' : '$language|POST|$uri|$graphQuery';
}

/// 一个可原子替换的快照。所有日期均使用 UTC。
final class CachedDocument {
  const CachedDocument({
    required this.body,
    required this.checkedAt,
    required this.expiresAt,
    required this.lifetime,
    this.etag,
    this.staleUntil,
  });

  final String body;
  final String? etag;
  final DateTime checkedAt;
  final DateTime expiresAt;
  final Duration lifetime;

  /// 仅在服务端明确允许时，临时故障可以复用过期内容。
  final DateTime? staleUntil;

  bool isFresh(DateTime now) => now.isBefore(expiresAt);
  bool canRecoverAt(DateTime now) => staleUntil?.isAfter(now) ?? false;
}

abstract interface class DocumentStore {
  /// 可重新下载的正文占用，不包含 SQLite 预留空间和个人资料。
  Stream<int> watchBodyBytes();
  Future<CachedDocument?> read(String key);
  Stream<CachedDocument?> watch(String key);
  Future<void> write(String key, CachedDocument document);
  Future<void> remove(String key);
  Future<void> clear();
}

/// 由 HTTP 适配器解释响应头。304 没有新的正文，沿用本地版本。
final class DocumentResponse {
  const DocumentResponse.modified(
    String this.body, {
    this.etag,
    this.lifetime,
    this.age = Duration.zero,
    this.staleIfError,
    this.storable = true,
  });

  const DocumentResponse.notModified({
    this.etag,
    this.lifetime,
    this.age = Duration.zero,
    this.staleIfError,
    this.storable = true,
  }) : body = null;

  final String? body;
  final String? etag;
  final Duration? lifetime;
  final Duration age;
  final Duration? staleIfError;
  final bool storable;
}

abstract interface class DocumentClient {
  Future<DocumentResponse> fetch(PublicResource resource, {String? etag});
}

enum FailureKind { offline, throttled, unavailable, restricted, invalid }

/// 向调用方提供可处理的错误。避免把响应体、URL 和底层堆栈写入界面。
final class ResourceFailure implements Exception {
  const ResourceFailure(this.kind, {this.retryAfter, this.status});

  final FailureKind kind;
  final Duration? retryAfter;
  final int? status;

  bool get isTemporary => switch (kind) {
    FailureKind.offline ||
    FailureKind.throttled ||
    FailureKind.unavailable => true,
    FailureKind.restricted || FailureKind.invalid => false,
  };

  @override
  String toString() => 'ResourceFailure($kind, $status)';
}
