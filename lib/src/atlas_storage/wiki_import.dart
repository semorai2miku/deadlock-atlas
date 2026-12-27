import 'dart:convert';
import 'dart:io';

import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/atlas_storage/wiki_edition.dart';
import 'package:luma/src/l10n/language.dart';
import 'package:sqlite3/sqlite3.dart';

const wikiApplicationId = 1096043603;
const wikiSchema = 2;

/// Both the package build and online importer write a fresh database. The
/// active book never has a writable connection, even if a transaction fails.
void writeWikiArchive(String path, WikiEdition edition) {
  if (File(path).existsSync()) throw StateError('WIKI target already exists');
  final db = sqlite3.open(path);
  try {
    db.execute('''
      PRAGMA application_id = $wikiApplicationId;
      PRAGMA user_version = $wikiSchema;
      PRAGMA foreign_keys = ON;
      BEGIN;
      CREATE TABLE edition (revision INTEGER PRIMARY KEY, digest TEXT NOT NULL);
      CREATE TABLE sources (
        title TEXT PRIMARY KEY,
        revision INTEGER NOT NULL,
        updated TEXT NOT NULL
      ) WITHOUT ROWID;
      CREATE TABLE pages (
        key TEXT PRIMARY KEY,
        kind TEXT NOT NULL,
        name TEXT NOT NULL,
        source TEXT NOT NULL REFERENCES sources(title),
        body TEXT NOT NULL
      ) WITHOUT ROWID;
      CREATE TABLE catalog (route TEXT PRIMARY KEY, body TEXT NOT NULL) WITHOUT ROWID;
      CREATE TABLE topics (
        chapter TEXT NOT NULL,
        position INTEGER NOT NULL,
        body TEXT NOT NULL,
        PRIMARY KEY (chapter, position)
      ) WITHOUT ROWID;
      CREATE TABLE credits (origin TEXT PRIMARY KEY, description TEXT NOT NULL) WITHOUT ROWID;
      INSERT INTO credits VALUES
        ('https://deadlock.wiki/', 'The Deadlock Wiki contributors · adapted and translated under CC BY-NC-SA 4.0'),
        ('https://creativecommons.org/licenses/by-nc-sa/4.0/', 'Attribution, noncommercial, share alike'),
        ('https://api.deadlock-api.com/', 'Game data via Deadlock API. Game content © Valve.');
    ''');
    db.execute('INSERT INTO edition VALUES (?,?)', [
      edition.revision,
      edition.digest,
    ]);
    _insert(db, 'INSERT INTO sources VALUES (?,?,?)', [
      for (final entry in edition.sources.entries)
        [entry.key, entry.value['revision'], entry.value['updated']],
    ]);
    for (final language in AppLanguage.values) {
      final prefix = language.pick('', 'en/');
      _insert(db, 'INSERT INTO pages VALUES (?,?,?,?,?)', [
        for (final e in edition.pages.entries)
          [
            '$prefix${e.key}',
            e.value['kind'],
            e.value[language.name]['name'],
            e.value['source'],
            jsonEncode(e.value[language.name]),
          ],
      ]);
      for (final route in ['heroes', 'items']) {
        db.execute('INSERT INTO catalog VALUES (?,?)', [
          '${prefix}assets/$route',
          jsonEncode(edition.catalog[language.name][route]),
        ]);
      }
    }
    if (edition.catalog['map'] case final Object map) {
      db.execute('INSERT INTO catalog VALUES (?,?)', [
        'assets/map',
        jsonEncode(map),
      ]);
    }
    for (final chapter in WikiChapter.values) {
      final topics = edition.topics[chapter.name] as List<Object?>;
      for (final (position, data) in topics.cast<WikiFields>().indexed) {
        final sources = data['sources'] as List<Object?>;
        db.execute('INSERT INTO topics VALUES (?,?,?)', [
          chapter.name,
          position,
          jsonEncode({
            ...data,
            'sources': {
              for (final title in sources.cast<String>())
                title: edition.sources[title]['revision'],
            },
          }),
        ]);
      }
    }
    db.execute('COMMIT');
    if (db.select('PRAGMA quick_check').single.values.single != 'ok') {
      throw const FormatException('Invalid WIKI database');
    }
  } finally {
    db.close();
  }
}

void _insert(Database db, String sql, List<List<Object?>> rows) {
  final statement = db.prepare(sql);
  try {
    for (final row in rows) {
      statement.execute(row);
    }
  } finally {
    statement.close();
  }
}
