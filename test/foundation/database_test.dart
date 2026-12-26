import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/storage.dart';

final class _SavePair implements CommandHandler<bool, String> {
  const _SavePair(this.preferences);
  final PreferenceStore preferences;

  @override
  Future<String> handle(bool shouldFail) async {
    await preferences.write('one', 'a');
    if (shouldFail) throw StateError('interrupted');
    await preferences.write('two', 'b');
    return 'done';
  }
}

void main() {
  CachedDocument snapshot(String body, int second) {
    final time = DateTime.utc(2026, 1, 1, 0, 0, second);
    return CachedDocument(
      body: body,
      checkedAt: time,
      expiresAt: time.add(const Duration(minutes: 1)),
      lifetime: const Duration(minutes: 1),
    );
  }

  test('缓存按最近校验时间淘汰，替换与清理不会改动偏好', () async {
    final db = LumaDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final docs = DriftDocuments(db, maxEntries: 2);
    final preferences = DriftPreferences(db);
    await preferences.write('mode', 'dark');
    await docs.write('a', snapshot('1', 1));
    await docs.write('b', snapshot('2', 2));
    await docs.write('a', snapshot('3', 3));
    await docs.write('c', snapshot('4', 4));
    expect((await docs.read('a'))?.body, '3');
    expect(await docs.read('b'), isNull);
    expect((await docs.read('c'))?.body, '4');
    expect(await preferences.read('mode'), 'dark');
  });

  test('按实际 UTF-8 字节数限制正文，单条过大不挤掉其它键', () async {
    final db = LumaDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final docs = DriftDocuments(db, maxBodyBytes: 10);
    await docs.write('a', snapshot('"中"', 1));
    await docs.write('b', snapshot('"文"', 2));
    expect(await docs.read('a'), isNotNull);
    await docs.write('c', snapshot('"三"', 3));
    expect(await docs.read('a'), isNull);
    await docs.write('c', snapshot('"三个字"', 4));
    expect(await docs.read('c'), isNull);
    expect((await docs.read('b'))?.body, '"文"');
    await docs.write('b', snapshot('"0123456789"', 5));
    expect(await docs.read('b'), isNull);
  });

  test('事务中途异常时整体回滚，之后仍能提交下一次写入', () async {
    final db = LumaDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final preferences = DriftPreferences(db);
    final command = TransactionalHandler(db, _SavePair(preferences));
    await expectLater(command.handle(true), throwsStateError);
    expect(await preferences.read('one'), isNull);
    expect(await command.handle(false), 'done');
    expect(await preferences.read('one'), 'a');
    expect(await preferences.read('two'), 'b');
    await preferences.remove('one');
    expect(await preferences.read('one'), isNull);
  });

  test('文件数据库重开后数据和时间精度保持，清缓存不丢偏好', () async {
    final dir = await Directory.systemTemp.createTemp('luma_test_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/test.sqlite');
    final first = LumaDatabase(NativeDatabase(file));
    final now = DateTime.utc(2026, 11, 18, 4, 2, 3, 745);
    try {
      await DriftPreferences(first).write('mode', 'dark');
      await DriftDocuments(first).write(
        'test',
        CachedDocument(
          body: '{"测试":1}',
          etag: '"a"',
          checkedAt: now,
          expiresAt: now.add(const Duration(minutes: 1)),
          lifetime: const Duration(minutes: 1),
        ),
      );
    } finally {
      await first.close();
    }
    final second = LumaDatabase(NativeDatabase(file));
    addTearDown(second.close);
    final docs = DriftDocuments(second);
    final record = await docs.read('test');
    expect(record?.checkedAt, now);
    expect(record?.body, '{"测试":1}');
    expect(record?.etag, '"a"');
    await docs.clear();
    expect(await docs.read('test'), isNull);
    expect(await DriftPreferences(second).read('mode'), 'dark');
  });
}
