import 'dart:convert';
import 'dart:isolate';

import 'package:luma/foundation.dart';

/// 页面只消费类型化结果。缓存中有可用数据时先展示，刷新失败不清空上次查询。
final class Snapshot<T> {
  const Snapshot(
    this.value,
    this.checkedAt, {
    this.refreshing = false,
    this.failure,
  });
  final T value;
  final DateTime checkedAt;
  final bool refreshing;
  final ResourceFailure? failure;
}

/// 单资源查询和需要多次批量读取的榜单都可以逐步交付快照。
abstract interface class QuerySource<T> {
  Object get identity;
  Stream<Snapshot<T>> open({bool force = false});
}

final class Query<T> implements QuerySource<T> {
  Query(
    this.cache,
    this.resource,
    this.parse, {
    this.reuseDecoded = false,
    this.needsUpgrade,
    this.bundled,
    this.bundledRevision,
  });
  final ({String body, DateTime updatedAt})? Function()? bundled;
  final int? bundledRevision;
  final bool Function(T value)? needsUpgrade;
  bool _upgradeAttempted = false;
  final bool reuseDecoded;
  (String, Future<T>)? _last;
  final ResourceCache cache;
  final PublicResource resource;
  final T Function(Object? json) parse;

  @override
  Object get identity => (cache, resource.key, bundledRevision);

  /// 只为跨页面共享的大型素材表保留最后一次解析。是否需要联网仍由缓存层决定。
  Future<T> _decode(String body) {
    if (!reuseDecoded) return _parse(body);
    final previous = _last;
    if (previous != null && previous.$1 == body) return previous.$2;
    final job = _parse(body);
    _last = (body, job);
    return job;
  }

  Future<T> _parse(String body) async {
    try {
      final mapper = parse;
      if (body.length > 128 * 1024) {
        return await Isolate.run(() => mapper(jsonDecode(body)));
      }
      return mapper(jsonDecode(body));
    } on FormatException {
      throw const ResourceFailure(FailureKind.invalid);
    }
  }

  @override
  Stream<Snapshot<T>> open({bool force = false}) async* {
    final local = await cache.read(resource);
    Snapshot<T>? first;
    final now = DateTime.now().toUtc();
    var reload = force;
    var requireBody = false;
    if (local != null &&
        (local.isFresh(now) ||
            local.staleUntil == null ||
            local.canRecoverAt(now))) {
      try {
        final value = await _decode(local.body);
        // 新旧快照共用一个键。首次读取旧格式时先交付本地内容，再补齐新增字段。
        requireBody = needsUpgrade?.call(value) ?? false;
        final fresh =
            local.isFresh(now) && !force && (!requireBody || _upgradeAttempted);
        first = Snapshot(value, local.checkedAt, refreshing: !fresh);
        yield first;
        if (fresh) return;
      } on ResourceFailure {
        reload = true;
      }
    }
    // 随包资料只填补首次使用时的空白，不写入网络缓存或沿用网络 ETag。
    final seed = first == null ? bundled?.call() : null;
    if (seed != null) {
      try {
        final value = await _decode(seed.body);
        first = Snapshot(value, seed.updatedAt, refreshing: true);
        yield first;
      } on ResourceFailure {
        // 随包资料损坏时仍然继续联网。
      }
    }
    try {
      if (requireBody) _upgradeAttempted = true;
      final result = await cache.load(
        resource,
        force: reload,
        requireBody: requireBody,
      );
      final doc = result.document;
      final value = first != null && doc.body == local?.body
          ? first.value
          : await _decode(doc.body);
      yield Snapshot(value, doc.checkedAt, failure: result.failure);
    } on ResourceFailure catch (error) {
      if (first != null &&
          error.kind != FailureKind.restricted &&
          error.status != 404) {
        yield Snapshot(first.value, first.checkedAt, failure: error);
      } else {
        rethrow;
      }
    }
  }
}
