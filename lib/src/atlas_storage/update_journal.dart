import 'package:drift/drift.dart';
import 'package:luma/src/atlas/updates.dart';
import 'package:luma/src/storage/database.dart';

/// 每次以一笔事务追加新公告和修订，远端只返回近期条目时保留历史记录。
final class DriftJournal implements JournalStore {
  const DriftJournal(this.db);
  final LumaDatabase db;

  @override
  Future<List<GameUpdate>> read() async {
    final rows = await db.select(db.journalEntries).get();
    final entries = <GameUpdate>[];
    for (final row in rows) {
      final link = Uri.tryParse(row.link);
      if (link == null || !GameUpdate.allowed(link)) continue;
      final source = GameUpdate.sourceOf(link);
      if (source == UpdateSource.bilibili &&
          link.path != '/read/cv${row.articleId}') {
        continue;
      }
      entries.add(
        GameUpdate(
          link: link,
          source: source,
          title: row.title,
          published: DateTime.fromMillisecondsSinceEpoch(
            row.publishedMs,
            isUtc: true,
          ),
          text: row.content,
          articleId: row.articleId,
          articleText: row.articleText,
        ),
      );
    }
    return entries;
  }

  @override
  Future<void> save(List<GameUpdate> rows) => db.batch((batch) {
    for (final row in rows) {
      batch.insert(
        db.journalEntries,
        JournalEntriesCompanion.insert(
          link: row.link.toString(),
          title: row.title,
          publishedMs: row.published.millisecondsSinceEpoch,
          content: row.text,
          articleId: Value(row.articleId),
          articleText: Value.absentIfNull(row.articleText),
        ),
        onConflict: DoUpdate(
          (_) => JournalEntriesCompanion(
            title: Value(row.title),
            publishedMs: Value(row.published.millisecondsSinceEpoch),
            content: Value(row.text),
            articleText: Value.absentIfNull(row.articleText),
          ),
        ),
      );
    }
  });
}
