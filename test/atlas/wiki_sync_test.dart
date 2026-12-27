import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/network.dart';
import 'package:luma/src/app/wiki_sync.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/atlas_storage/wiki_shelf.dart';
import 'package:luma/src/deadlock/api.dart';

import '../support/fake_http.dart';
import '../support/sample_feeds.dart';

void main() {
  const bundled = 'assets/wiki/atlas.sqlite';
  final raw = File('wiki/atlas.json').readAsStringSync();
  final base = (jsonDecode(raw) as Map<String, dynamic>)['revision'] as int;
  String update(int n) => raw
      .replaceFirst('"revision": $base', '"revision": ${base + n}')
      .replaceFirst('"武器与弹道"', '"武器与弹道 $n"');

  late Directory dir;
  late ScriptedHttp wire;
  late DioDocumentClient client;
  late MemoryPreferences prefs;
  late WikiSync sync;
  late DeadlockApi api;
  late DateTime now;
  final activated = <int>[];
  const tag = 'W/"abc-456"';
  const headers = {'etag': tag, 'vary': 'Authorization,Accept-Encoding'};

  void start() {
    final shelf = WikiShelf(() async => dir, bundled: bundled);
    api = DeadlockApi(
      ResourceCache(
        MemoryDocuments(),
        GameDocuments(SampleFeeds()..offline = true),
      ),
      wiki: shelf.current,
    );
    final service = WikiSync(shelf, prefs, client.publicFile, (book) {
      api.replaceWiki(book);
      activated.add(book.revision);
    }, clock: () => now);
    sync = service;
    addTearDown(service.dispose);
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('atlas-wiki-sync-');
    addTearDown(() => dir.deleteSync(recursive: true));
    activated.clear();
    wire = ScriptedHttp();
    client = DioDocumentClient(adapter: wire);
    addTearDown(client.close);
    prefs = MemoryPreferences();
    now = DateTime.utc(2026, 12, 28);
    start();
  });

  test('同版无需重写，短时重启不请求，手动检查与到期使用 ETag，重入合并', () async {
    wire.next(200, body: raw, headers: headers);
    final pending = sync.check();
    expect(sync.check(manual: true), same(pending));
    final initial = api.wiki!.revision;
    expect(
      await pending,
      initial == base ? WikiCheck.current : WikiCheck.updated,
    );
    expect(
      wire.requests.single.uri.toString(),
      'https://raw.githubusercontent.com/semorai2miku/deadlock-atlas/main/wiki/atlas.json',
    );
    expect(wire.requests.single.headers.containsKey('authorization'), isFalse);
    if (initial == base) {
      expect(activated, isEmpty);
      expect(dir.listSync(), isEmpty);
    }
    sync.dispose();
    start();
    expect(await sync.check(), WikiCheck.current);
    expect(wire.requests, hasLength(1));
    wire.next(304, headers: headers);
    expect(await sync.check(manual: true), WikiCheck.current);
    expect(wire.requests.last.headers['if-none-match'], tag);
    now = now.add(WikiSync.interval);
    wire.next(304);
    expect(await sync.check(), WikiCheck.current);
    expect(wire.requests, hasLength(3));
    expect(wire.requests.last.headers['if-none-match'], tag);
  });

  test('热切换与离线重启沿用新读本，连续升级保留上版，损坏时回退并丢弃错误 ETag', () async {
    final pendingQuery = api.items();
    for (var i = 1; i <= 3; i++) {
      wire.next(200, body: update(i), headers: headers);
      expect(await sync.check(manual: true), WikiCheck.updated);
      expect(api.wiki!.topics(WikiChapter.combat).first.title, '武器与弹道 $i');
      expect(api.wiki!.revision, base + i);
    }
    expect(pendingQuery.identity, isNot(api.items().identity));
    expect(
      (await pendingQuery.open().first).value.shop.length,
      greaterThan(90),
    );
    expect(activated, [base + 1, base + 2, base + 3]);
    sync.dispose();
    start();
    expect(await sync.check(), WikiCheck.current);
    expect(api.wiki!.revision, base + 3);
    expect(wire.requests, hasLength(3));

    sync.dispose();
    File('${dir.path}/atlas-wiki-0.sqlite').writeAsStringSync('incomplete');
    start();
    wire.next(503);
    expect(await sync.check(), WikiCheck.unavailable);
    expect(wire.requests.last.headers['if-none-match'], isNull);
    expect(api.wiki!.revision, base + 2);
    expect(api.wiki!.page('hero/72')!.traits, isNotEmpty);
  });

  test('旧版本、同版本不同正文、错误页和残缺文件不改变有效书库与 ETag', () async {
    wire.next(200, body: update(2), headers: headers);
    expect(await sync.check(), WikiCheck.updated);
    final saved = prefs.values.values.single;
    for (final body in [
      update(1),
      update(2).replaceFirst('武器与弹道', '测试标题'),
      '<html>bad gateway</html>',
      '{"schema":1,"revision":123456789012}',
      update(3).replaceFirst('"schema": 1', '"schema": 7'),
    ]) {
      wire.next(200, body: body, headers: const {'etag': '"bad"'});
      expect(await sync.check(manual: true), WikiCheck.unavailable);
      expect(wire.requests.last.headers['if-none-match'], tag);
      expect(prefs.values.values.single, saved);
      expect(api.wiki!.revision, base + 2);
    }
    expect(activated, [base + 2]);
    expect(dir.listSync().where((e) => e.path.endsWith('.tmp')), isEmpty);
  });

  test('公开文件限制体积，不接受重定向、禁止落库或无条件 304', () async {
    Future<DocumentResponse> get() =>
        client.publicFile(WikiSync.source, maxBytes: 4);
    wire.next(200, body: '中文');
    await expectLater(get(), throwsA(isA<ResourceFailure>()));
    wire.next(302, headers: {'location': 'https://example.org/redirect'});
    await expectLater(get(), throwsA(isA<ResourceFailure>()));
    wire.next(200, body: '{}', headers: {'cache-control': 'no-store'});
    await expectLater(get(), throwsA(isA<ResourceFailure>()));
    wire.next(304);
    await expectLater(get(), throwsA(isA<ResourceFailure>()));
    wire.next(200, body: '1234');
    expect((await get()).body, '1234');
  });

  test('关闭期间抵达的响应不访问资料库或通知页面', () async {
    final gate = Completer<DocumentResponse>();
    final entered = Completer<void>();
    final object = WikiSync(
      WikiShelf(() async => dir, bundled: bundled),
      prefs,
      (_, {required maxBytes, etag}) {
        entered.complete();
        return gate.future;
      },
      (_) => fail('unexpected update'),
    );
    final run = object.check();
    await entered.future;
    object.dispose();
    gate.complete(DocumentResponse.modified(update(3)));
    expect(await run, WikiCheck.unavailable);
    expect(prefs.values, isEmpty);
  });
}
