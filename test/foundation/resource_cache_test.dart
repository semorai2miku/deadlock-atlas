import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/network.dart';
import 'package:luma/storage.dart';

import '../support/fake_http.dart';

void main() {
  const payload = '{"count":1}';
  final target = PublicResource(
    Uri.https('example.test', '/sample'),
    language: 'zh-CN',
  );
  late ScriptedHttp http;
  late ResourceCache cache;
  late DriftDocuments documents;
  late DateTime now;

  setUp(() {
    final db = LumaDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    http = ScriptedHttp();
    final client = DioDocumentClient(adapter: http);
    addTearDown(client.close);
    now = DateTime.utc(2026);
    documents = DriftDocuments(db);
    cache = ResourceCache(documents, client, clock: () => now);
  });

  test('无凭据的公开 HTTPS 地址按语言和筛选条件独立缓存', () {
    expect(
      () => PublicResource(Uri.parse('http://example.test/')),
      throwsArgumentError,
    );
    expect(
      () => PublicResource(Uri.parse('https://user@example.test/')),
      throwsArgumentError,
    );
    expect(PublicResource(target.uri, language: 'en').key, isNot(target.key));
    expect(
      PublicResource(
        Uri.https('example.test', '/sample', {'v': '2'}),
        language: 'zh-CN',
      ).key,
      isNot(target.key),
    );
  });

  test('SQLite 实时统计 UTF-8 正文字节，替换和清理后用量同步变化', () async {
    final sizes = StreamIterator(cache.watchBodyBytes());
    addTearDown(sizes.cancel);
    Future<void> expectSize(int bytes) async {
      expect(await sizes.moveNext(), isTrue);
      expect(sizes.current, bytes);
    }

    await expectSize(0);
    http.next(200, body: '"比利"');
    await cache.load(target);
    await expectSize(8);
    http.next(200, body: '"AA"');
    await cache.load(target, force: true);
    await expectSize(4);
    await cache.clear();
    await expectSize(0);
  });

  test('慢查询可以单独延长接收等待，普通请求与连接超时保持原值', () async {
    http.next(200, body: payload);
    http.next(200, body: payload);
    await cache.load(
      PublicResource(target.uri, receiveTimeout: const Duration(seconds: 35)),
    );
    await cache.load(target);
    expect(http.requests.first.receiveTimeout, const Duration(seconds: 35));
    expect(http.requests.last.receiveTimeout, const Duration(seconds: 20));
    expect(http.requests.first.connectTimeout, const Duration(seconds: 8));
  });

  test('订阅只读库，20 个并发请求合并为一次，命中时零网络', () async {
    final stream = StreamIterator(cache.watch(target));
    addTearDown(stream.cancel);
    expect(await stream.moveNext(), isTrue);
    expect(stream.current, isNull);
    expect(http.requests, isEmpty);
    http.next(200, body: payload, headers: {'cache-control': 'max-age=60'});
    final batch = await Future.wait(
      List.generate(20, (_) => cache.load(target)),
    );
    expect(batch.every((r) => r.document.body == payload), isTrue);
    expect(await stream.moveNext(), isTrue);
    expect(stream.current, payload);
    expect((await cache.load(target)).origin, CacheOrigin.local);
    expect(http.requests, hasLength(1));
    expect(http.requests.single.headers['accept-language'], 'zh-CN');
  });

  test('Age 抵扣有效期，到期带 ETag 校验，304 不丢内容', () async {
    http.next(
      200,
      body: payload,
      headers: {
        'etag': '"v1"',
        'age': '50',
        'cache-control': 'public, max-age=60',
      },
    );
    final first = await cache.load(target);
    expect(first.document.expiresAt, now.add(const Duration(seconds: 10)));
    now = now.add(const Duration(seconds: 9));
    expect((await cache.load(target)).origin, CacheOrigin.local);
    http.next(304);
    now = now.add(const Duration(seconds: 1));
    final result = await cache.load(target);
    expect(result.origin, CacheOrigin.revalidated);
    expect(http.requests.last.headers['if-none-match'], '"v1"');
    expect(result.document.body, payload);
    expect(result.document.expiresAt, now.add(const Duration(minutes: 1)));
    expect((await documents.read(target.key))?.etag, '"v1"');
  });

  test('no-store 和未知 Vary 均禁止落库', () async {
    for (final headers in [
      {'cache-control': 'no-store'},
      {'vary': 'authorization'},
      {'vary': '*'},
    ]) {
      http.next(200, body: payload, headers: headers);
      expect((await cache.load(target)).document.body, payload);
      expect(await documents.read(target.key), isNull);
    }
    expect(http.requests, hasLength(3));
  });

  test('304 更新订阅中的时间，随后 no-store 移除已保存的版本', () async {
    http.next(
      200,
      body: payload,
      headers: {'etag': '"v1"', 'cache-control': 'max-age=30'},
    );
    await cache.load(target);
    final snapshots = StreamIterator(cache.watchDocument(target));
    addTearDown(snapshots.cancel);
    expect(await snapshots.moveNext(), isTrue);
    expect(snapshots.current?.checkedAt, now);
    now = now.add(const Duration(seconds: 31));
    http.next(304, headers: {'etag': '"v2"'});
    await cache.load(target);
    expect(await snapshots.moveNext(), isTrue);
    expect(snapshots.current?.checkedAt, now);
    expect(snapshots.current?.etag, '"v2"');
    http.next(304, headers: {'cache-control': 'no-store'});
    await cache.load(target, force: true);
    expect(await snapshots.moveNext(), isTrue);
    expect(snapshots.current, isNull);
    expect(http.requests, hasLength(3));
  });

  test('重复校验器或无效缓存年龄不覆盖上个版本', () async {
    http.next(200, body: payload);
    await cache.load(target);
    for (final headers in [
      {
        'etag': ['"a"', '"b"'],
      },
      {
        'age': ['-5'],
      },
    ]) {
      http.replies.add(ResponseBody.fromString('[]', 200, headers: headers));
      await expectLater(
        cache.load(target),
        throwsA(
          isA<ResourceFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.invalid,
          ),
        ),
      );
      expect((await documents.read(target.key))?.body, payload);
    }
  });

  test('冲突有效期与 must-revalidate 不允许故障时擅自回退', () async {
    for (final directive in [
      'max-age=30, max-age=60, stale-if-error=30',
      'max-age=0, must-revalidate, stale-if-error=30',
      'max-age=60, no-cache, stale-if-error=30',
    ]) {
      http.next(200, body: payload, headers: {'cache-control': directive});
      final result = await cache.load(target);
      expect(result.document.isFresh(now), isFalse);
      http.next(503);
      await expectLater(cache.load(target), throwsA(isA<ResourceFailure>()));
    }
  });

  test('503 有多个 Retry-After 时按最长时间暂停，等待按资源隔离', () async {
    http.replies.add(
      ResponseBody.fromString(
        '',
        503,
        headers: {
          'retry-after': ['5', '30', 'invalid'],
        },
      ),
    );
    await expectLater(cache.load(target), throwsA(isA<ResourceFailure>()));
    now = now.add(const Duration(seconds: 10));
    await expectLater(
      cache.load(target),
      throwsA(
        isA<ResourceFailure>().having(
          (e) => e.retryAfter,
          'retryAfter',
          const Duration(seconds: 20),
        ),
      ),
    );
    http.next(200, body: payload);
    await cache.load(PublicResource(target.uri, language: 'en'));
    expect(http.requests, hasLength(2));
  });

  test('限流按 Retry-After 暂停，即使强制刷新也不反复请求', () async {
    http.next(429, headers: {'retry-after': '30'});
    final throttled = throwsA(
      isA<ResourceFailure>().having(
        (e) => e.kind,
        'kind',
        FailureKind.throttled,
      ),
    );
    await expectLater(cache.load(target), throttled);
    await expectLater(cache.load(target, force: true), throttled);
    expect(http.requests, hasLength(1));
    now = now.add(const Duration(seconds: 30));
    http.next(200, body: payload);
    expect((await cache.load(target)).origin, CacheOrigin.downloaded);
  });

  test('暂时故障只能在服务器允许的窗口内返回旧数据，403 清理本地记录', () async {
    http.next(
      200,
      body: payload,
      headers: {'cache-control': 'max-age=0, stale-if-error=30'},
    );
    await cache.load(target);
    http.next(503);
    expect((await cache.load(target)).origin, CacheOrigin.stale);
    now = now.add(const Duration(seconds: 30));
    http.next(503);
    await expectLater(cache.load(target), throwsA(isA<ResourceFailure>()));
    http.next(403);
    await expectLater(cache.load(target), throwsA(isA<ResourceFailure>()));
    expect(await documents.read(target.key), isNull);
  });

  test('异常正文不覆盖上个版本，更新可以再次尝试', () async {
    http.next(200, body: payload);
    await cache.load(target);
    http.next(200, body: '<html>error</html>');
    await expectLater(cache.load(target), throwsA(isA<ResourceFailure>()));
    expect((await documents.read(target.key))?.body, payload);
    http.next(200, body: '[]');
    expect((await cache.load(target)).document.body, '[]');
  });

  test('清理之前开始的慢请求不得覆盖新一轮请求', () async {
    final oldResponse = Completer<ResponseBody>();
    http.replies.add(oldResponse.future);
    final pending = cache.load(target);
    while (http.requests.isEmpty) {
      await Future<void>.delayed(Duration.zero);
    }
    await cache.clear();
    http.next(200, body: '{"new":true}');
    await cache.load(target);
    oldResponse.complete(ResponseBody.fromString(payload, 200));
    await pending;
    expect((await documents.read(target.key))?.body, '{"new":true}');
  });
}
