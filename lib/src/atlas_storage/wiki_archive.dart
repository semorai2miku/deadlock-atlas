import 'dart:convert';

import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/l10n/language.dart';
import 'package:sqlite3/sqlite3.dart';

/// 只读访问随发行版一起打包的图鉴。按主键读取，页面重建时复用已解码条目。
final class WikiArchive implements WikiBook {
  WikiArchive._(this._db, this.updatedAt, [this._language = AppLanguage.zh]);
  final AppLanguage _language;
  late final WikiArchive _other = WikiArchive._(
    _db,
    updatedAt,
    _language == AppLanguage.zh ? AppLanguage.en : AppLanguage.zh,
  );

  @override
  WikiBook localized(AppLanguage language) =>
      language == _language ? this : _other;
  final Database _db;
  final DateTime updatedAt;
  final _pages = <String, WikiPage?>{};
  String _term = '';
  Set<String> _matches = const {};

  static WikiArchive? open(String path) {
    Database? db;
    try {
      db = sqlite3.open(path, mode: OpenMode.readOnly);
      db.execute('PRAGMA trusted_schema = OFF; PRAGMA query_only = ON;');
      if (db.select('PRAGMA application_id').single.values.first !=
              1096043603 ||
          db.select('PRAGMA user_version').single.values.first != 1) {
        db.close();
        return null;
      }
      final updated = db
          .select('SELECT max(updated) AS stamp FROM sources')
          .single['stamp'];
      if (updated is! String) throw const FormatException('图鉴缺少修订时间');
      return WikiArchive._(db, DateTime.parse(updated));
    } on Exception {
      db?.close();
      return null;
    }
  }

  @override
  WikiPage? page(String key) => _pages.putIfAbsent(key, () {
    try {
      final row = _db
          .select(
            '''
        SELECT source, revision, body FROM pages
        JOIN sources ON sources.title = pages.source WHERE pages.key = ?
      ''',
            [_language.pick(key, 'en/$key')],
          )
          .firstOrNull;
      if (row == null) return null;
      final data = jsonDecode(row['body'] as String) as Map<String, dynamic>;
      List<String> lines(String field) =>
          (data[field] as List?)?.whereType<String>().toList() ?? const [];
      List<WikiMetric> metrics(String field) => [
        for (final raw
            in (data[field] as List? ?? const [])
                .whereType<Map<String, dynamic>>())
          WikiMetric(
            key: raw['key'] as String? ?? '',
            computed: raw['computed'] == true,
            label: raw['label'] as String,
            value: raw['value'] as String,
            detail: raw['detail'] as String? ?? '',
            tone:
                MetricTone.values.asNameMap()[raw['tone']] ??
                MetricTone.neutral,
          ),
      ];
      final weapon = data['weapon'] as Map<String, dynamic>?;
      return WikiPage(
        title: row['source'] as String,
        revision: row['revision'] as int,
        summary: data['summary'] as String? ?? '',
        weapon: weapon == null
            ? null
            : (
                name: weapon['name'] as String,
                note: weapon['note'] as String,
                singleHit: weapon['singleHit'] == true,
                canCrit: weapon['canCrit'] != false,
              ),
        tags: lines('tags'),
        traits: lines('traits'),
        notes: lines('notes'),
        headers: metrics('headers'),
        hidden: lines('hidden'),
        values: metrics('values'),
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    } on SqliteException {
      return null;
    }
  });

  @override
  WikiDocument? catalog(String route) {
    if (route != 'assets/heroes' && route != 'assets/items') return null;
    try {
      final row = _db.select('SELECT body FROM catalog WHERE route = ?', [
        _language.pick(route, 'en/$route'),
      ]).firstOrNull;
      final body = row?['body'];
      return body is String ? (body: body, updatedAt: updatedAt) : null;
    } on SqliteException {
      return null;
    }
  }

  /// 仅在检索词变化时查询。instr 按字面匹配，百分号不会被当作通配符。
  @override
  Set<String> search(String term) {
    final needle = term.trim().toLowerCase();
    if (needle.isEmpty) return const {};
    if (needle == _term) return _matches;
    try {
      final results = _db.select(
        r'''
        SELECT key FROM pages
        WHERE instr(lower(name), ?1) OR instr(lower(source), ?1)
           OR instr(json_extract(body, '$.summary', '$.notes', '$.tags', '$.traits',
                                  '$.weapon.name', '$.weapon.note'), ?1)
      ''',
        [needle],
      );
      _matches = Set.unmodifiable(
        results.map(
          (row) => (row['key'] as String).replaceFirst(RegExp('^en/'), ''),
        ),
      );
      _term = needle;
      return _matches;
    } on SqliteException {
      return const {};
    }
  }

  void close() {
    _pages.clear();
    _db.close();
  }
}
