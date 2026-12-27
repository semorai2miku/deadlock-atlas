import 'dart:convert';

import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/atlas_storage/wiki_import.dart';
import 'package:luma/src/l10n/language.dart';
import 'package:sqlite3/sqlite3.dart';

/// 只读访问安装包或本机资料库。不同语言共享连接，各自缓存解码结果。
final class WikiArchive implements WikiBook {
  WikiArchive._(
    this._db,
    this.updatedAt,
    this.revision,
    this.digest, [
    this._language = AppLanguage.zh,
  ]);
  final AppLanguage _language;
  late final WikiArchive _other = WikiArchive._(
    _db,
    updatedAt,
    revision,
    digest,
    _language == AppLanguage.zh ? AppLanguage.en : AppLanguage.zh,
  );

  @override
  WikiBook localized(AppLanguage language) =>
      language == _language ? this : _other;
  final Database _db;
  final DateTime updatedAt;
  @override
  final int revision;
  final String digest;
  final _chapters = <WikiChapter, List<WikiTopic>>{};
  final _pages = <String, WikiPage?>{};
  String _term = '';
  Set<String> _matches = const {};

  static WikiArchive? open(String path, {bool verify = false}) {
    Database? db;
    try {
      db = sqlite3.open(path, mode: OpenMode.readOnly);
      db.execute('PRAGMA trusted_schema = OFF; PRAGMA query_only = ON;');
      if (db.select('PRAGMA application_id').single.values.first !=
              wikiApplicationId ||
          db.select('PRAGMA user_version').single.values.first != wikiSchema ||
          (verify &&
              db.select('PRAGMA quick_check(1)').single.values.first != 'ok')) {
        db.close();
        return null;
      }
      final updated = db
          .select('SELECT max(updated) AS stamp FROM sources')
          .single['stamp'];
      if (updated is! String) throw const FormatException('图鉴缺少修订时间');
      final row = db.select('SELECT revision, digest FROM edition').single;
      final revision = row['revision'];
      final digest = row['digest'];
      if (revision is! int ||
          revision <= 0 ||
          digest is! String ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
        throw const FormatException('WIKI 版本信息无效');
      }
      return WikiArchive._(db, DateTime.parse(updated), revision, digest);
    } on StateError {
      db?.close();
      return null;
    } on Exception {
      db?.close();
      return null;
    }
  }

  @override
  List<WikiTopic> topics(WikiChapter chapter) => _chapters.putIfAbsent(
    chapter,
    () {
      final rows = _db.select(
        'SELECT body FROM topics WHERE chapter = ? ORDER BY position',
        [chapter.name],
      );
      return List<WikiTopic>.unmodifiable(
        rows.map((row) {
          final raw = jsonDecode(row['body'] as String) as Map<String, dynamic>;
          final content = raw[_language.name] as Map<String, dynamic>;
          final sources = raw['sources'] as Map<String, dynamic>;
          return WikiTopic(
            id: raw['id'] as String,
            title: content['title'] as String,
            lead: content['lead'] as String,
            parts: [
              for (final part in content['parts'] as List<dynamic>)
                (
                  heading: part['heading'] as String,
                  body: part['body'] as String,
                ),
            ],
            sources: [
              for (final source in sources.entries)
                WikiPage(title: source.key, revision: source.value as int),
            ],
          );
        }),
      );
    },
  );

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
    if (!const {
      'assets/heroes',
      'assets/items',
      'assets/map',
    }.contains(route)) {
      return null;
    }
    try {
      final row = _db.select('SELECT body FROM catalog WHERE route = ?', [
        route == 'assets/map' ? route : _language.pick(route, 'en/$route'),
      ]).firstOrNull;
      final body = row?['body'];
      return body is String ? (body: body, updatedAt: updatedAt) : null;
    } on SqliteException {
      return null;
    }
  }

  @override
  late final Map<int, Set<String>> heroNames = _readHeroNames();

  Map<int, Set<String>> _readHeroNames() {
    final names = <int, Set<String>>{};
    try {
      for (final row in _db.select(
        "SELECT key, name, source FROM pages WHERE kind = 'hero'",
      )) {
        final id = int.tryParse((row['key'] as String).split('/').last);
        if (id != null) {
          (names[id] ??= <String>{})
            ..add(row['name'] as String)
            ..add(row['source'] as String);
        }
      }
    } on SqliteException {
      return const {};
    }
    return Map.unmodifiable(names);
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
           OR instr(lower(json_extract(body, '$.summary', '$.notes', '$.tags', '$.traits',
                                  '$.weapon.name', '$.weapon.note')), ?1)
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
    _chapters.clear();
    _db.close();
  }
}
