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
  const DriftDocuments(this._db);
  final LumaDatabase _db;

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
  Future<void> write(String key, CachedDocument document) async {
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
