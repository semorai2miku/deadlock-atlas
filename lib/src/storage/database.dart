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

/// 本机保存的游戏公告。中文摘要、正文分列，目录同步不能覆盖已下载的正文。
@DataClassName('JournalRow')
class JournalEntries extends Table {
  TextColumn get link => text()();
  TextColumn get title => text()();
  IntColumn get publishedMs => integer()();
  TextColumn get content => text()();
  IntColumn get articleId => integer().nullable()();
  TextColumn get articleText => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {link};
}

/// 每个应用容器仅开一个连接。测试可注入内存或临时文件执行器。
@DriftDatabase(tables: [ResourceEntries, PreferenceEntries, JournalEntries])
class LumaDatabase extends _$LumaDatabase implements UnitOfWork {
  LumaDatabase(super.executor);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.createTable(journalEntries);
    },
  );

  @override
  Future<T> run<T>(Future<T> Function() action) => transaction(action);
}
