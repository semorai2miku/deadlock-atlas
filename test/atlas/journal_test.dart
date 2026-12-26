import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/updates.dart';
import 'package:luma/src/atlas_storage/update_journal.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/update_feed.dart';
import 'package:luma/src/desk/journal_controller.dart';
import 'package:luma/storage.dart';

import '../support/sample_feeds.dart';

final class _RecordingJournal extends MemoryJournal {
  final writes = <List<GameUpdate>>[];
  @override
  Future<void> save(List<GameUpdate> rows) async {
    writes.add(rows);
    await super.save(rows);
  }
}

final class _News extends SampleFeeds {
  bool throttle = false;
  bool noStorage = false;
  bool changeOfficial = false;
  bool reviseLatest = false;
  int? next;
  @override
  Future<DocumentResponse> fetch(
    PublicResource resource, {
    String? etag,
  }) async {
    final reply = await super.fetch(resource, etag: etag);
    return noStorage
        ? DocumentResponse.modified(reply.body!, storable: false)
        : reply;
  }

  @override
  Object sample(Uri uri) {
    if (uri.path.endsWith('/view') && throttle) return {'code': -509};
    if (uri.path.endsWith('/patches') && reviseLatest) {
      final records = super.sample(uri) as List;
      (records.first as Map)['content'] = '<p>Corrected sample</p>';
      return records;
    }
    if (uri.path.endsWith('/patches') && changeOfficial) {
      return [
        {
          'title': 'New patch',
          'pub_date': '2026-12-26T00:00:00Z',
          'link': 'https://store.steampowered.com/news/app/1422450/view/888888',
          'content': '<p>A new version</p>',
        },
      ];
    }
    if (uri.path.endsWith('/articles') && next != null) {
      return {
        'code': 0,
        'data': {
          'articles': [
            {
              'title': '中文修复',
              'id': next,
              'publish_time': 1798243200,
              'summary': '新摘要',
            },
          ],
        },
      };
    }
    return super.sample(uri);
  }
}

void main() {
  JournalController open(JournalStore store, _News source) {
    final controller = JournalController(
      store,
      UpdateFeed(GameDocuments(source)),
    );
    addTearDown(controller.dispose);
    return controller;
  }

  test('同一次启动仅检查一次，中文正文已同步则下次只检查官方，清理普通缓存不影响离线读取', () async {
    final db = LumaDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = DriftJournal(db);
    final source = _News();
    final initial = open(store, source);
    await Future.wait([initial.start(), initial.start()]);
    expect(source.paths, [
      '/v2/patches',
      '/x/article/list/web/articles',
      '/x/article/view',
    ]);
    expect(initial.journal.official, hasLength(2));
    expect(initial.journal.chinese, hasLength(9));
    expect(initial.journal.chinese.first.articleText, contains('英雄调整'));
    expect(initial.journal.needsChinese, isFalse);
    await DriftDocuments(db).clear();
    source.requests.clear();
    final second = open(store, source);
    await second.start();
    await second.download(second.journal.chinese.first);
    expect(source.paths, ['/v2/patches']);
    source.offline = true;
    final lost = open(store, source);
    await lost.start();
    expect(lost.journal.official.first.text, 'Sample patch');
    expect(lost.journal.chinese.first.articleText, contains('英雄调整'));
    expect(lost.officialError?.kind, FailureKind.offline);
    expect(source.paths, ['/v2/patches', '/v2/patches']);
  });

  test('重复检查不重写数据库，已发布的公告修订只写变化的一条', () async {
    final store = _RecordingJournal();
    final source = _News();
    final book = open(store, source);
    await book.start();
    store.writes.clear();
    final second = open(store, source);
    await second.start();
    expect(store.writes, isEmpty);
    final latest = second.journal.chinese.first;
    final index = await UpdateFeed(GameDocuments(source)).list(chinese: true);
    expect(second.journal.changes(index), isEmpty);
    source.reviseLatest = true;
    await second.check();
    expect(store.writes.single.single.text, 'Corrected sample');
    expect(second.journal.official.first.text, 'Corrected sample');
    expect(second.journal.chinese.first.articleText, latest.articleText);
    expect(second.journal.chinese.first.complete, isTrue);
  });

  test('官方领先时重新取中文目录，不重复下载旧正文，等时后停止，远端换页保留本地历史', () async {
    final store = MemoryJournal();
    final source = _News();
    final first = open(store, source);
    await first.start();
    source.changeOfficial = true;
    source.requests.clear();
    final behind = open(store, source);
    await behind.start();
    expect(behind.journal.official, hasLength(3));
    expect(behind.journal.needsChinese, isTrue);
    expect(source.paths, ['/v2/patches', '/x/article/list/web/articles']);
    source.next = 90000;
    source.requests.clear();
    await behind.check();
    expect(behind.journal.chinese.first.articleId, 90000);
    expect(behind.journal.chinese, hasLength(10));
    expect(
      behind.journal.chinese.first.published,
      behind.journal.official.first.published,
    );
    expect(behind.journal.needsChinese, isFalse);
    expect(source.paths, [
      '/v2/patches',
      '/x/article/list/web/articles',
      '/x/article/view',
    ]);
    source.requests.clear();
    await behind.check();
    expect(source.paths, ['/v2/patches']);
  });

  test('正文限频不冒充已完成，重开仅补正文，并发查看旧文章合并请求', () async {
    final source = _News()..throttle = true;
    final store = MemoryJournal();
    final book = open(store, source);
    await book.start();
    expect(book.chineseError?.kind, FailureKind.throttled);
    expect(book.journal.chinese.first.complete, isFalse);
    expect(book.journal.needsChinese, isTrue);
    await book.saveHistory();
    expect(book.historyPaused, isTrue);
    expect(source.paths.where((p) => p.endsWith('/view')), hasLength(1));
    source
      ..throttle = false
      ..requests.clear();
    final restored = open(store, source);
    await restored.start();
    expect(source.paths, ['/v2/patches', '/x/article/view']);
    final older = restored.journal.chinese.last;
    await Future.wait([restored.download(older), restored.download(older)]);
    await restored.download(older);
    expect(source.paths.where((p) => p.endsWith('/view')), hasLength(2));
    expect(restored.pending, 7);
  });

  test('禁止存储的回复不会写入本地归档，也不触发中文请求', () async {
    final source = _News()..noStorage = true;
    final store = MemoryJournal();
    final book = open(store, source);
    await book.start();
    expect(book.officialError?.kind, FailureKind.restricted);
    expect(store.records, isEmpty);
    expect(source.requests, hasLength(1));
  });

  test('离线正文保存到磁盘，目录更新和重开数据库都不丢正文', () async {
    final dir = await Directory.systemTemp.createTemp('atlas-news-test-');
    addTearDown(() async => dir.delete(recursive: true));
    final file = File('${dir.path}/data.sqlite');
    final first = LumaDatabase(NativeDatabase(file));
    try {
      final store = DriftJournal(first);
      final source = _News();
      final book = open(store, source);
      await book.start();
      await store.save(
        await UpdateFeed(GameDocuments(source)).list(chinese: true),
      );
    } finally {
      await first.close();
    }
    final second = LumaDatabase(NativeDatabase(file));
    addTearDown(second.close);
    final journal = Journal(await DriftJournal(second).read());
    expect(journal.chinese.first.complete, isTrue);
    expect(journal.official, hasLength(2));
  });

  test('升级时离线导入旧缓存的官方公告和已读专栏，摘要缺失不会错配', () async {
    final source = _News();
    final client = GameDocuments(source);
    final cache = ResourceCache(MemoryDocuments(), client);
    final api = DeadlockApi(cache);
    await api.updates(chinese: false).open().last;
    await api.updates(chinese: true).open().last;
    await api.article(80009).open().last;
    source.requests.clear();
    source.offline = true;
    final store = MemoryJournal();
    final book = JournalController(store, UpdateFeed(client, legacy: cache));
    addTearDown(book.dispose);
    await book.start();
    expect(source.paths, ['/v2/patches']);
    final archive = book.journal;
    expect(archive.translation(archive.official.first)?.articleId, 80009);
    expect(archive.translation(archive.official.last), isNull);
    expect(archive.chinese.first.complete, isTrue);
    expect(archive.chinese.last.complete, isFalse);
    expect(store.records, hasLength(11));
  });

  test('数据库从第一版升级时保留偏好和原来的表', () async {
    final db = LumaDatabase(
      NativeDatabase.memory(
        setup: (sqlite) {
          sqlite.execute(
            'CREATE TABLE preference_entries (preference_key TEXT NOT NULL PRIMARY KEY, value TEXT NOT NULL)',
          );
          sqlite.execute(
            "INSERT INTO preference_entries VALUES ('layout','keep')",
          );
          sqlite.execute(
            'CREATE TABLE resource_entries (resource_key TEXT NOT NULL PRIMARY KEY, body TEXT NOT NULL, etag TEXT, checked_ms INTEGER NOT NULL, expires_ms INTEGER NOT NULL, lifetime_ms INTEGER NOT NULL, stale_until_ms INTEGER)',
          );
          sqlite.execute('PRAGMA user_version=1');
        },
      ),
    );
    addTearDown(db.close);
    expect(await DriftPreferences(db).read('layout'), 'keep');
    final book = open(DriftJournal(db), _News());
    await book.start();
    expect(book.storageError, isFalse);
    expect(await DriftJournal(db).read(), hasLength(11));
    expect(await DriftPreferences(db).read('layout'), 'keep');
  });
}
