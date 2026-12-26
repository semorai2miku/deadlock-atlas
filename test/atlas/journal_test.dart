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
  bool failSteam = false;
  bool failVersions = false;
  bool noStorage = false;
  bool changeOfficial = false;
  bool reviseLatest = false;
  @override
  Future<DocumentResponse> fetch(
    PublicResource resource, {
    String? etag,
  }) async {
    if ((failSteam && resource.uri.host == 'store.steampowered.com') ||
        (failVersions && resource.uri.path == '/v2/patches')) {
      throw const ResourceFailure(FailureKind.offline);
    }
    final reply = await super.fetch(resource, etag: etag);
    return noStorage
        ? DocumentResponse.modified(reply.body!, storable: false)
        : reply;
  }

  @override
  Object sample(Uri uri) {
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

  test('一次启动只检查一次，两端共用本地存档，无第三方专栏请求', () async {
    final store = MemoryJournal();
    final source = _News();
    final book = open(store, source);
    await Future.wait([book.start(), book.start()]);
    expect(
      source.requests.map((r) => r.host),
      unorderedEquals(['api.deadlock-api.com', 'store.steampowered.com']),
    );
    expect(book.versions.value, hasLength(2));
    expect(book.journal.official, hasLength(9));
    expect(book.journal.chineseCount, 9);
    expect(
      book.journal.translation(book.journal.official.first)?.text,
      contains('英雄调整'),
    );
    expect(store.records, hasLength(11));
    final offline = open(store, _News()..offline = true);
    await offline.start();
    expect(offline.journal.official, hasLength(9));
    expect(offline.versions.value, hasLength(2));
    expect(
      offline.journal.translation(offline.journal.official.first)?.title,
      '节日商店与平衡性调整',
    );
  });

  test('相同内容不重写；官方原文修订只写一条，更新目录不能删历史', () async {
    final store = _RecordingJournal();
    final source = _News();
    final book = open(store, source);
    await book.start();
    store.writes.clear();
    await Future.wait([book.check(), book.check()]);
    expect(store.writes, isEmpty);
    source.reviseLatest = true;
    await book.check();
    expect(store.writes.single.single.text, 'Corrected sample');
    source.reviseLatest = false;
    source.changeOfficial = true;
    await book.check();
    expect(book.journal.official, hasLength(10));
    expect(book.journal.official.first.title, 'New patch');
    expect(book.journal.translation(book.journal.official.first), isNull);
    expect(book.journal.chineseCount, 9);
  });

  test('Steam 离线保留补丁，版本目录离线仍可阅读官方中文', () async {
    final english = open(MemoryJournal(), _News()..failSteam = true);
    await english.start();
    expect(english.journal.official, hasLength(2));
    expect(english.chineseError?.kind, FailureKind.offline);
    final chinese = open(MemoryJournal(), _News()..failVersions = true);
    await chinese.start();
    expect(chinese.journal.official.first.chinese, isTrue);
    expect(chinese.officialError?.kind, FailureKind.offline);
    expect(chinese.versions.value, isEmpty);
  });

  test('服务端禁止保存的响应不进入本地数据库', () async {
    final store = MemoryJournal();
    final book = open(store, _News()..noStorage = true);
    await book.start();
    expect(store.records, isEmpty);
    expect(book.officialError?.kind, FailureKind.restricted);
    expect(book.chineseError?.kind, FailureKind.restricted);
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
    expect(journal.chineseCount, 9);
    expect(journal.official, hasLength(9));
    expect(journal.translation(journal.official.first)?.text, contains('英雄调整'));
  });

  test('旧版离线缓存只导入官方公告', () async {
    final source = _News();
    final cache = ResourceCache(MemoryDocuments(), GameDocuments(source));
    await DeadlockApi(cache).updates(chinese: false).open().last;
    final archive = Journal(
      await UpdateFeed(GameDocuments(source), legacy: cache).importPrevious(),
    );
    expect(archive.official, hasLength(2));
    expect(archive.chineseCount, 0);
    expect(source.requests, hasLength(1));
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
