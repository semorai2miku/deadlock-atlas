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

final class Query<T> {
  Query(this.cache, this.resource, this.parse);
  final ResourceCache cache;
  final PublicResource resource;
  final T Function(Object? json) parse;

  Future<T> _decode(String body) async {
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

  Stream<Snapshot<T>> open({bool force = false}) async* {
    final local = await cache.read(resource);
    Snapshot<T>? first;
    final now = DateTime.now().toUtc();
    var reload = force;
    if (local != null &&
        (local.isFresh(now) ||
            local.staleUntil == null ||
            local.canRecoverAt(now))) {
      try {
        final fresh = local.isFresh(now) && !force;
        first = Snapshot(
          await _decode(local.body),
          local.checkedAt,
          refreshing: !fresh,
        );
        yield first;
        if (fresh) return;
      } on ResourceFailure {
        reload = true;
      }
    }
    try {
      final result = await cache.load(resource, force: reload);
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
