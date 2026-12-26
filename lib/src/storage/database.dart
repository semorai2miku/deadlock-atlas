import 'package:drift/drift.dart';
import 'package:luma/foundation.dart';

part 'database.g.dart';

/// 可清理的网络数据和用户偏好使用独立的表，避免清理时误删。
@DataClassName('ResourceRow')
class ResourceEntries extends Table {
  TextColumn get resourceKey => text()();
  TextColumn get body => text()();
  TextColumn get etag => text().nullable()();
  IntColumn get checkedMs => integer()();
  IntColumn get expiresMs => integer()();
  IntColumn get lifetimeMs => integer()();
  IntColumn get staleUntilMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {resourceKey};
}

@DataClassName('PreferenceRow')
class PreferenceEntries extends Table {
  TextColumn get preferenceKey => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {preferenceKey};
}

/// 每个应用容器仅开一个连接。测试可注入内存或临时文件执行器。
@DriftDatabase(tables: [ResourceEntries, PreferenceEntries])
class LumaDatabase extends _$LumaDatabase implements UnitOfWork {
  LumaDatabase(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  Future<T> run<T>(Future<T> Function() action) => transaction(action);
}
