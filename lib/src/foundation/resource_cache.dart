import 'package:luma/src/foundation/document.dart';

enum CacheOrigin { local, downloaded, revalidated, stale }

/// 过期回退时保留失败原因，让展示层能明确标注数据状态。
final class ResourceResult {
  const ResourceResult(this.document, this.origin, {this.failure});
  final CachedDocument document;
  final CacheOrigin origin;
  final ResourceFailure? failure;
}

/// 每个数据容器创建一个实例。订阅永远只读本地，显式调用 [load] 才会联网。
final class ResourceCache {
  ResourceCache(this._store, this._client, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DocumentStore _store;
  final DocumentClient _client;
  final DateTime Function() _clock;
  final _active = <String, Future<ResourceResult>>{};
  final _retryAt = <String, DateTime>{};
  int _generation = 0;

  DateTime get _now => _clock().toUtc();

  Stream<int> watchBodyBytes() => _store.watchBodyBytes().distinct();

  /// 只读本地快照，调用方可在发起条件请求前先显示上次同步的资料。
  Future<CachedDocument?> read(PublicResource resource) =>
      _store.read(resource.key);

  /// 保留校验时间，供宿主标记过期状态。订阅本身不会触发刷新。
  Stream<CachedDocument?> watchDocument(PublicResource resource) =>
      _store.watch(resource.key);

  /// 只关心正文时，304 重新校验不会导致内容重绘。
  Stream<String?> watch(PublicResource resource) =>
      watchDocument(resource).map((value) => value?.body).distinct();

  /// 当客户端存储格式升级时，需要原始正文重新解析，旧 ETag 无法完成这一步。
  Future<ResourceResult> load(
    PublicResource resource, {
    bool force = false,
    bool requireBody = false,
  }) {
    final key = resource.key;
    final running = _active[key];
    if (running != null) return running;

    final generation = _generation;
    final task = _load(resource, force, generation, requireBody).whenComplete(
      () {
        if (_generation == generation) {
          final _ = _active.remove(key);
        }
      },
    );
    _active[key] = task;
    return task;
  }

  /// 在清理开始前发起的请求可以结束，但不再有权回填缓存。
  Future<void> clear() {
    _generation++;
    _active.clear();
    return _store.clear();
  }

  Future<ResourceResult> _load(
    PublicResource resource,
    bool force,
    int generation,
    bool requireBody,
  ) async {
    final key = resource.key;
    final local = await _store.read(key);
    final now = _now;
    if (!force && !requireBody && local != null && local.isFresh(now)) {
      return ResourceResult(local, CacheOrigin.local);
    }

    try {
      final retryAt = _retryAt[key];
      if (retryAt != null && now.isBefore(retryAt)) {
        throw ResourceFailure(
          FailureKind.throttled,
          retryAfter: retryAt.difference(now),
        );
      }
      _retryAt.removeWhere((_, until) => !until.isAfter(now));
      final reply = await _client.fetch(
        resource,
        etag: requireBody ? null : local?.etag,
      );
      final next = _merge(reply, local);
      if (generation == _generation) {
        if (reply.storable) {
          await _store.write(key, next);
        } else {
          await _store.remove(key);
        }
      }
      final origin = reply.body == null
          ? CacheOrigin.revalidated
          : CacheOrigin.downloaded;
      return ResourceResult(next, origin);
    } on ResourceFailure catch (error) {
      if (generation == _generation) {
        if (error.kind == FailureKind.restricted) await _store.remove(key);
        if (error.retryAfter case final delay?) {
          _retryAt.putIfAbsent(key, () => _now.add(delay));
        }
      }
      if (error.isTemporary && local != null && local.canRecoverAt(_now)) {
        return ResourceResult(local, CacheOrigin.stale, failure: error);
      }
      rethrow;
    }
  }

  CachedDocument _merge(DocumentResponse reply, CachedDocument? previous) {
    final existing = reply.body == null ? previous : null;
    final body = reply.body ?? existing?.body;
    if (body == null) throw const ResourceFailure(FailureKind.invalid);

    final now = _now;
    // 没有指定有效期的响应保留正文供条件请求用，不能无限期视为新鲜。
    final lifetime = reply.lifetime ?? existing?.lifetime ?? Duration.zero;
    final expiresAt = now.add(lifetime - reply.age);
    final priorGrace = existing?.staleUntil?.difference(existing.expiresAt);
    final grace =
        reply.staleIfError ?? (reply.lifetime == null ? priorGrace : null);
    return CachedDocument(
      body: body,
      checkedAt: now,
      etag: reply.etag ?? existing?.etag,
      lifetime: lifetime,
      expiresAt: expiresAt,
      staleUntil: grace == null ? null : expiresAt.add(grace),
    );
  }
}
