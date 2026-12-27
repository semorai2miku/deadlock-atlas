import 'package:drift/drift.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/storage/database.dart';

final class DriftPreferences implements PreferenceStore {
  const DriftPreferences(this._db);
  final LumaDatabase _db;

  @override
  Future<String?> read(String key) async {
    final row = await (_db.select(
      _db.preferenceEntries,
    )..where((table) => table.preferenceKey.equals(key))).getSingleOrNull();
    return row?.value;
  }

  @override
  Future<void> write(String key, String value) async {
    await _db
        .into(_db.preferenceEntries)
        .insertOnConflictUpdate(
          PreferenceRow(preferenceKey: key, value: value),
        );
  }

  @override
  Future<void> remove(String key) async {
    await (_db.delete(
      _db.preferenceEntries,
    )..where((table) => table.preferenceKey.equals(key))).go();
  }
}

final class DriftDocuments implements DocumentStore {
  const DriftDocuments(
    this._db, {
    this.maxEntries = 512,
    this.maxBodyBytes = 32 * 1024 * 1024,
  }) : assert(maxEntries >= 0),
       assert(maxBodyBytes >= 0);

  final LumaDatabase _db;
  final int maxEntries;

  /// 仅限制可重新下载的正文总量，不含 SQLite 的索引、页面和用户偏好。
  final int maxBodyBytes;

  @override
  Stream<int> watchBodyBytes() => _db
      .customSelect(
        'SELECT coalesce(sum(octet_length(body)), 0) AS bytes FROM resource_entries',
        readsFrom: {_db.resourceEntries},
      )
      .watchSingle()
      .map((row) => row.read<int>('bytes'));

  Selectable<CachedDocument> _query(String key) {
    return (_db.select(
      _db.resourceEntries,
    )..where((table) => table.resourceKey.equals(key))).map(
      (row) => CachedDocument(
        body: row.body,
        etag: row.etag,
        checkedAt: _utc(row.checkedMs),
        expiresAt: _utc(row.expiresMs),
        lifetime: Duration(milliseconds: row.lifetimeMs),
        staleUntil: row.staleUntilMs == null ? null : _utc(row.staleUntilMs!),
      ),
    );
  }

  static DateTime _utc(int ms) =>
      DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);

  @override
  Future<CachedDocument?> read(String key) => _query(key).getSingleOrNull();

  @override
  Stream<CachedDocument?> watch(String key) => _query(key).watchSingleOrNull();

  @override
  Future<void> write(String key, CachedDocument document) {
    // 单个字符至少占一个字节，超大响应可直接跳过。精确字节数交给 SQLite。
    if (maxEntries == 0 || document.body.length > maxBodyBytes) {
      return remove(key);
    }
    return _db.transaction(() async {
      await _db
          .into(_db.resourceEntries)
          .insertOnConflictUpdate(
            ResourceRow(
              resourceKey: key,
              body: document.body,
              etag: document.etag,
              checkedMs: document.checkedAt.millisecondsSinceEpoch,
              expiresMs: document.expiresAt.millisecondsSinceEpoch,
              lifetimeMs: document.lifetime.inMilliseconds,
              staleUntilMs: document.staleUntil?.millisecondsSinceEpoch,
            ),
          );
      await _trim();
    });
  }

  /// 按最近校验时间保留，读取不产生额外写入。超出总预算的单条记录
  /// 先排除，避免它挤掉所有小记录。与写入处在同一个事务里。
  Future<void> _trim() async {
    await _db.customUpdate(
      '''
      WITH sizes AS (
        SELECT rowid AS id, checked_ms, octet_length(body) AS bytes
        FROM resource_entries
      ), ranked AS (
        SELECT id, row_number() OVER recent AS position,
               sum(bytes) OVER recent AS used
        FROM sizes WHERE bytes <= ?1
        WINDOW recent AS (ORDER BY checked_ms DESC, id DESC)
      )
      DELETE FROM resource_entries WHERE rowid NOT IN (
        SELECT id FROM ranked WHERE used <= ?1 AND position <= ?2
      )
      ''',
      variables: [Variable.withInt(maxBodyBytes), Variable.withInt(maxEntries)],
      updates: {_db.resourceEntries},
    );
  }

  @override
  Future<void> remove(String key) async {
    await (_db.delete(
      _db.resourceEntries,
    )..where((table) => table.resourceKey.equals(key))).go();
  }

  @override
  Future<void> clear() async {
    await _db.delete(_db.resourceEntries).go();
  }
}
