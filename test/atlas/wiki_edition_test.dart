import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/atlas_storage/wiki_archive.dart';
import 'package:luma/src/atlas_storage/wiki_edition.dart';
import 'package:luma/src/atlas_storage/wiki_import.dart';
import 'package:luma/src/deadlock/catalog_codec.dart';
import 'package:luma/src/l10n/language.dart';

void main() {
  final document = File('wiki/atlas.json').readAsStringSync();
  final edition = WikiEdition.parse(document);

  test('所有英雄都能用中英文名称离线检索，忽略大小写、间隔和连接符', () {
    final book = WikiArchive.open('assets/wiki/atlas.sqlite')!;
    addTearDown(book.close);
    for (final language in AppLanguage.values) {
      final data = jsonDecode(
        book.localized(language).catalog('assets/heroes')!.body,
      );
      final heroes = heroesFrom(data, language: language);
      final index = HeroSearch(heroes, book.heroNames);
      for (final entry in heroes.entries) {
        final names = book.heroNames[entry.key]!;
        expect(
          names.any((n) => RegExp('[A-Za-z]').hasMatch(n)),
          isTrue,
          reason: entry.value.name,
        );
        for (final name in names) {
          expect(
            index.matches(entry.key, '  ${name.toUpperCase()}  '),
            isTrue,
            reason: name,
          );
        }
      }
      int id(String name) =>
          book.heroNames.entries.singleWhere((e) => e.value.contains(name)).key;
      expect(index.matches(id('Mo & Krill'), 'Mo and Krill'), isTrue);
      expect(index.matches(id('Grey Talon'), 'grey-talon'), isTrue);
      expect(index.matches(id('Lady Geist'), 'ladygeist'), isTrue);
      expect(index.matches(id('Billy'), 'GRAVES'), isFalse);
      expect(index.matches(id('Billy'), '比利'), isTrue);
    }
  });

  test('仓库与离线库相同版次必须同一份资料，允许单独发布新版 WIKI', () {
    final directory = Directory.systemTemp.createTempSync('atlas-edition-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/test.sqlite');
    writeWikiArchive(file.path, edition);
    final book = WikiArchive.open(file.path, verify: true)!;
    addTearDown(book.close);
    expect(book.revision, edition.revision);
    expect(book.digest, edition.digest);
    final bundled = WikiArchive.open('assets/wiki/atlas.sqlite', verify: true)!;
    addTearDown(bundled.close);
    expect(bundled.revision, lessThanOrEqualTo(edition.revision));
    if (bundled.revision == edition.revision) {
      expect(
        bundled.digest,
        edition.digest,
        reason: '编辑 wiki/atlas.json 之后请提高 revision',
      );
      for (final language in AppLanguage.values) {
        for (final route in ['assets/heroes', 'assets/items', 'assets/map']) {
          expect(
            bundled.localized(language).catalog(route)!.body,
            book.localized(language).catalog(route)!.body,
          );
        }
      }
    }
    expect(() => writeWikiArchive(file.path, edition), throwsStateError);
  });

  test('中英文主题顺序与来源一致，两套英雄、技能和物品数据可离线解析', () {
    final dir = Directory.systemTemp.createTempSync('atlas-translation-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/current.sqlite');
    writeWikiArchive(file.path, edition);
    final book = WikiArchive.open(file.path)!;
    addTearDown(book.close);
    final english = book.localized(AppLanguage.en);
    for (final chapter in WikiChapter.values) {
      final articles = edition.topics[chapter.name] as List<dynamic>;
      for (final content in articles.cast<WikiFields>()) {
        expect(content.keys, unorderedEquals(['id', 'sources', 'zh', 'en']));
        for (final lang in AppLanguage.values) {
          final article = content[lang.name] as WikiFields;
          expect(article.keys, unorderedEquals(['title', 'lead', 'parts']));
        }
      }
    }
    for (final chapter in WikiChapter.values) {
      final chinese = book.topics(chapter);
      final translated = english.topics(chapter);
      expect(translated.map((t) => t.id), chinese.map((t) => t.id));
      expect(chinese.length, greaterThanOrEqualTo(8));
      for (final (i, item) in translated.indexed) {
        expect(
          item.sources.map((s) => s.original),
          chinese[i].sources.map((s) => s.original),
        );
        expect(item.sources.every((p) => WikiPage.allowed(p.original)), isTrue);
        expect(item.matches(item.parts.last.body.toUpperCase()), isTrue);
        expect(chinese[i].matches(chinese[i].parts.first.heading), isTrue);
      }
    }
    expect(book.topics(WikiChapter.map).any((t) => t.matches('复活水晶')), isTrue);
    expect(
      english.topics(WikiChapter.match).any((t) => t.matches('pLAceMEnts')),
      isTrue,
    );
    expect(english.page('hero/72')!.traits.first, contains('light melee'));
    expect(english.search('轻击后摇'), contains('hero/72'));
    expect(book.search('LIGHT MELEE'), contains('hero/72'));
    final heroes = heroesFrom(
      jsonDecode(english.catalog('assets/heroes')!.body),
    );
    final items = itemsFrom(jsonDecode(english.catalog('assets/items')!.body));
    expect(heroes[72]!.name, 'Billy');
    for (final hero in heroes.values) {
      final heroKey = 'hero/${hero.id}';
      final en = english.page(heroKey)!;
      expect(en.summary, isNotEmpty);
      String dps(WikiPage page) =>
          page.values.singleWhere((m) => m.key == 'reloadDps').value;
      expect(dps(en), dps(book.page(heroKey)!), reason: heroKey);
      expect(double.parse(dps(en)), greaterThan(0), reason: heroKey);
      for (final key in hero.skills) {
        expect(english.page(key)!.notes, isNotEmpty);
        expect(items.byName[key]!.skillLevels, hasLength(3));
      }
    }
    for (final page in edition.pages.entries) {
      expect(english.page(page.key), isNotNull);
      expect(
        jsonEncode(page.value['en']),
        isNot(matches(RegExp('[\u3400-\u9fff]'))),
      );
    }
  });

  test('拒绝残缺数据、未知格式、越界外链、分类错误与双语索引错位', () {
    void reject(void Function(WikiFields) change) {
      final data = jsonDecode(document) as WikiFields;
      change(data);
      expect(() => WikiEdition.parse(jsonEncode(data)), throwsFormatException);
    }

    reject((d) => d['schema'] = 2);
    reject((d) => d['revision'] = -1);
    reject((d) => d['sources']['Billy'] = null);
    reject((d) => d['topics']['map'][0]['en']['parts'] = <Object?>[]);
    reject((d) => d['topics']['combat'][0]['sources'] = ['unknown']);
    reject((d) => d['pages']['hero/72']['en']['weapon']['note'] = '');
    reject((d) => d['pages']['hero/72']['kind'] = 'skill');
    reject((d) => d['catalog']['zh']['items'][4]['class_name'] = 'unknown');
    reject(
      (d) => d['catalog']['en']['heroes'][1]['items']['signature4'] = 'bad',
    );
    reject(
      (d) =>
          d['catalog']['zh']['heroes'][0]['images']['icon_image_small_webp'] =
              'https://example.org/test.webp',
    );
    reject((d) => d['catalog']['en']['items'].removeLast());
    expect(
      () => WikiEdition.parse('x' * (WikiEdition.maxBytes + 1)),
      throwsFormatException,
    );
  });
}
