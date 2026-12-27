// Optional extraction aid for editors. This intermediate Chinese snapshot
// never overwrites the curated bilingual release database (tool/wiki/build.dart).
import 'dart:convert';
import 'dart:io';

import 'package:luma/src/deadlock/catalog_codec.dart';
import 'package:luma/src/deadlock/json_fields.dart';
import 'package:sqlite3/sqlite3.dart';

import 'localize.dart';

Map<String, List<String>> _notes(String name, int columns) {
  final result = <String, List<String>>{};
  for (final line in File('tool/wiki/zh/$name.txt').readAsLinesSync()) {
    if (line.trim().isEmpty) continue;
    final cells = line.split('|');
    if (cells.length != columns ||
        result.containsKey(cells.first) ||
        cells.any((s) => s.trim().isEmpty)) {
      throw FormatException('检查 $name 中的 ${cells.first}');
    }
    result[cells.first] = cells.skip(1).toList();
  }
  return result;
}

void main(List<String> args) {
  final path = args.isEmpty ? 'build/wiki' : args.single;
  Object read(String name) =>
      jsonDecode(File('$path/$name.json').readAsStringSync()) as Object;
  final source = GuideCompiler(
    fields(read('snapshot')),
    rows(read('heroes')),
    rows(read('items')),
  );
  final output = File('build/wiki/zh-base.sqlite');
  output.parent.createSync(recursive: true);
  final scratch = Directory('build/wiki')..createSync(recursive: true);
  final temporary = File(
    '${scratch.path}/atlas-$pid-${DateTime.now().microsecondsSinceEpoch}.tmp',
  );
  try {
    final database = sqlite3.open(temporary.path);
    try {
      source.build(database);
    } finally {
      database.close();
    }
    temporary.renameSync(output.path);
  } finally {
    if (temporary.existsSync()) temporary.deleteSync();
  }
  stdout.writeln('图鉴 ${output.lengthSync()} 字节');
}

final class GuideCompiler {
  GuideCompiler(this.snapshot, this.heroes, this.items);
  final Json snapshot;
  final List<Json> heroes;
  final List<Json> items;
  late final byKey = {
    for (final item in items) item['class_name'] as String: item,
  };
  late final heroNotes = _notes('heroes', 6);
  late final innates = _notes('innates', 2);
  late final weaponNotes = _notes('weapons', 2);
  late final itemNotes = _notes('items', 2);
  late final introductions = _notes('introductions', 2);
  late final revisions = fields(
    jsonDecode(File('tool/wiki/zh/revisions.json').readAsStringSync()),
  );
  late final heroData = _data('HeroData');
  late final abilities = _data('AbilityCards');
  late final itemData = _data('ItemData');
  late final itemCards = _data('ItemCards');

  Json _data(String name) =>
      fields(jsonDecode(fields(snapshot['Data:$name.json'])['text'] as String));

  void build(Database db) {
    final changed = snapshot.keys.where(
      (title) => fields(snapshot[title])['revision'] != revisions[title],
    );
    if (changed.isNotEmpty) {
      throw StateError('这些页面的修订与中文稿不符，请先核对变更：${changed.join('、')}');
    }
    db.execute('''
      PRAGMA user_version = 1;
      PRAGMA application_id = 1096043603;
      PRAGMA foreign_keys = ON;
      BEGIN;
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
      CREATE TABLE catalog (
        route TEXT PRIMARY KEY,
        body TEXT NOT NULL
      ) WITHOUT ROWID;
      CREATE TABLE credits (origin TEXT PRIMARY KEY, description TEXT NOT NULL) WITHOUT ROWID;
      INSERT INTO credits VALUES
        ('https://deadlock.wiki/', 'The Deadlock Wiki contributors · 中文选编与排版，CC BY-NC-SA 4.0'),
        ('https://creativecommons.org/licenses/by-nc-sa/4.0/', '署名、非商业性使用、相同方式共享'),
        ('https://api.deadlock-api.com/', '游戏数据与中文本地化来自 Deadlock API，游戏内容归 Valve 所有');
    ''');
    final sources = <String>{};
    String register(String title) {
      final page = fields(snapshot[title]);
      final resolved = page['title'] as String?;
      if (resolved == null ||
          page['revision'] == null ||
          page['text'] is! String) {
        throw StateError('Wiki 缺少条目 $title');
      }
      if (sources.add(resolved)) {
        db.execute('INSERT INTO sources VALUES (?, ?, ?)', [
          resolved,
          page['revision'],
          page['time'],
        ]);
      }
      return resolved;
    }

    for (final table in ['HeroData', 'AbilityCards', 'ItemData', 'ItemCards']) {
      register('Data:$table.json');
    }
    void save(String key, String kind, String name, String title, Json body) {
      db.execute('INSERT INTO pages VALUES (?, ?, ?, ?, ?)', [
        key,
        kind,
        name,
        register(title),
        jsonEncode(body),
      ]);
    }

    final included = <String>{};
    for (final hero in heroes) {
      final slug = hero['class_name'] as String;
      final data = fields(heroData[slug]);
      final id = hero['id'];
      if (id != data['Id']) throw StateError('英雄编号不一致 $slug');
      final notes = heroNotes.remove('$id');
      final weapon = weaponNotes.remove('$id')?.single;
      if (notes == null || weapon == null) throw StateError('英雄尚未校对 $slug');
      final title = data['Name'] as String;
      final source = fields(snapshot[title])['text'] as String;
      final hasInnate = RegExp(
        r'^==\s*Innate\s*==\s*$',
        multiLine: true,
        caseSensitive: false,
      ).hasMatch(source);
      final traits = innates.remove('$id')?.single.split('/');
      if (hasInnate != (traits != null)) {
        throw StateError('请核对 $title 的天生特性章节');
      }
      final loadout = fields(hero['items']);
      save('hero/$id', 'hero', hero['name'] as String, title, {
        ...heroPage(
          data,
          notes.first,
          byKey[loadout['weapon_primary']]!,
          weapon,
        ),
        'traits': ?traits,
      });
      included.add(loadout['weapon_primary'] as String);
      for (var n = 1; n <= 4; n++) {
        final card = fields(fields(abilities[slug])['$n']);
        final key = card['Key'] as String;
        final skill = byKey[key]!;
        if (loadout['signature$n'] != key) {
          throw StateError('英雄技能顺序已变化 $slug $n $key');
        }
        included.add(key);
        save(key, 'skill', skill['name'] as String, title, {
          'summary': ?introductions.remove(key)?.single,
          ...abilityPage(card, skill, data, notes[n]),
        });
      }
    }

    final compact = compactItems(items);
    final catalog = itemsFrom(compact);
    for (final entry in itemData.entries) {
      final data = fields(entry.value);
      if (data['IsDisabled'] != false ||
          data['Tier'] == null ||
          data['Slot'] == null ||
          data['Name'] == null) {
        continue;
      }
      final key = entry.key;
      final item = byKey[key];
      final info = catalog.byName[key];
      if (item == null || item['id'] != data['Id'] || info == null) {
        throw StateError('物品编号不一致 $key');
      }
      included.add(key);
      final card = fields(itemCards[key]);
      final intro = introductions.remove(key)?.single;
      if (info.effects.isEmpty && intro == null) {
        throw StateError('物品缺少中文介绍 $key');
      }
      save(key, 'item', info.name, data['Name'] as String, {
        'summary': ?intro,
        ...itemPage(card, item, itemNotes.remove(key)?.single),
      });
    }
    if (innates.isNotEmpty ||
        weaponNotes.isNotEmpty ||
        itemNotes.isNotEmpty ||
        heroNotes.isNotEmpty ||
        introductions.isNotEmpty) {
      throw StateError(
        '有尚未匹配的中文资料 ${itemNotes.keys} ${heroNotes.keys} ${innates.keys} ${introductions.keys}',
      );
    }

    // Keep a normalized offline copy, separate from the normal HTTP cache.
    final subset = compact
        .where((i) => included.contains(i['class_name']))
        .toList();
    db.execute("INSERT INTO catalog VALUES ('assets/heroes', ?)", [
      jsonEncode(compactHeroes(heroes)),
    ]);
    db.execute("INSERT INTO catalog VALUES ('assets/items', ?)", [
      jsonEncode(subset),
    ]);
    db.execute('COMMIT; VACUUM;');
    if (db.select('PRAGMA integrity_check').single.values.first != 'ok' ||
        db.select('PRAGMA foreign_key_check').isNotEmpty) {
      throw StateError('图鉴完整性检查失败');
    }
    for (final row in db.select(
      'SELECT kind, count(*) AS n FROM pages GROUP BY kind',
    )) {
      stdout.writeln('${row['kind']} ${row['n']}');
    }
  }
}
