import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/atlas_storage/wiki_archive.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/catalog_codec.dart';

import '../support/sample_feeds.dart';

void main() {
  late WikiArchive book;
  setUp(() {
    book = WikiArchive.open('assets/wiki/atlas.sqlite')!;
    addTearDown(book.close);
  });

  test('天生特性单独收录并可检索，比利的轻击与解锁后回弹分开说明', () {
    final heroes = heroesFrom(jsonDecode(book.catalog('assets/heroes')!.body));
    final ids = heroes.keys.where(
      (id) => book.page('hero/$id')!.traits.isNotEmpty,
    );
    expect(ids, unorderedEquals([18, 20, 72, 79, 81, 84, 85]));
    final billy = book.page('hero/72')!;
    expect(billy.traits.first, contains('不会打断换弹'));
    expect(billy.traits.last, contains('35%'));
    expect(book.search('轻击后摇'), contains('hero/72'));
  });

  test('中文维基索引覆盖所有上架物品、英雄、技能与强化，来源指向对应修订', () {
    final heroes = heroesFrom(jsonDecode(book.catalog('assets/heroes')!.body));
    final catalog = itemsFrom(jsonDecode(book.catalog('assets/items')!.body));
    expect(heroes.length, greaterThanOrEqualTo(44));
    for (final hero in heroes.values) {
      final page = book.page('hero/${hero.id}')!;
      expect(page.summary, isNotEmpty);
      expect(page.weapon?.note, isNotEmpty);
      expect(page.weapon?.name, isNotEmpty);
      expect(page.original.host, 'deadlock.wiki');
      expect(WikiPage.allowed(page.original), isTrue);
      expect(page.original.queryParameters['oldid'], '${page.revision}');
      expect(hero.skills, hasLength(4));
      for (final key in hero.skills) {
        final skill = catalog.byName[key]!;
        final record = book.page(key)!;
        expect(record.title, page.title);
        expect(record.notes, isNotEmpty);
        expect(skill.skillLevels, hasLength(3));
        expect(skill.skillLevels, everyElement(isNotEmpty));
        expect(skill.description, isNot(matches(RegExp('[a-zA-Z]{2}'))));
        final prose = [record.summary, ...skill.effects].join();
        expect(prose, isNotEmpty, reason: skill.key);
        expect(
          prose,
          isNot(matches(RegExp(r'[a-zA-Z]{2}|（\s*）|a b i l i t y'))),
          reason: skill.key,
        );
        for (final value in [...record.headers, ...record.values]) {
          expect(value.key, isNotEmpty);
          expect(value.label, matches(RegExp(r'[\u3400-\u9fff]')));
        }
      }
    }
    for (final item in catalog.byName.values.where((e) => e.kind != null)) {
      final page = book.page(item.key)!;
      expect(
        [...page.notes, ...page.values, ...page.tags],
        isNotEmpty,
        reason: item.key,
      );
      expect(item.name, matches(RegExp(r'[\u3400-\u9fff]')));
      expect(
        [page.summary, ...item.effects].join(),
        isNotEmpty,
        reason: item.key,
      );
      expect(item.effects.join(), isNot(matches(RegExp('[a-zA-Z]{2}'))));
      for (final line in [...item.stats, ...item.corrupted, ...item.enhanced]) {
        expect(line.label, isNot(matches(RegExp('[a-zA-Z]{2}'))));
      }
    }
    final slam = book.page('ability_punkgoat_ult')!;
    for (final (id, expected) in [
      (8, 75.24),
      (64, 47.39),
      (66, 72.98),
      (88, 29.52),
    ]) {
      final weapon = catalog.weapons[heroes[id]!.weapon]!;
      final info = book.page('hero/$id')!.weapon!;
      expect(
        weapon.peakDps(singleHit: info.singleHit),
        closeTo(expected, 0.01),
      );
    }
    expect(book.page('upgrade_ricochet')!.tags, isNot(contains('敌方建筑')));
    expect(slam.headers.map((p) => p.label), containsAll(['引导', '充能', '冷却']));
    expect(
      slam.values.map((p) => p.label),
      containsAll(['近战伤害', '元灵伤害', '击飞时长']),
    );
    expect(slam.notes.join(), contains('定身'));
    expect(book.page('upgrade_ricochet')!.notes.join(), contains('特斯拉弹'));
    expect(book.page('upgrade_hand_warmers')!.summary, contains('免疫'));
    expect(book.page('upgrade_white_elephant'), isNotNull);
    expect(book.page('upgrade_white_elephant_gift'), isNotNull);
    expect(book.page('nonexistent'), isNull);
    expect(book.catalog('players/rank'), isNull);
  });

  test('离线检索武器、技能、目标和机制，英文词不区分大小写', () {
    expect(book.search('朋克摇滚羊'), contains('hero/72'));
    expect(book.search('向下猛击'), contains('ability_punkgoat_ult'));
    expect(book.search('  riCOchet '), contains('upgrade_ricochet'));
    expect(book.search('额外暴击伤害'), contains('upgrade_ricochet'));
    expect(book.search('免疫射速降低'), contains('upgrade_hand_warmers'));
    expect(book.search('   '), isEmpty);
    expect(book.search('__%'), isEmpty);
  });

  test('图鉴只允许打开固定许可和具体历史版本', () {
    final link = book.page('hero/72')!.original;
    expect(WikiPage.allowed(WikiPage.license), isTrue);
    expect(WikiPage.allowed(link.replace(host: 'example.org')), isFalse);
    expect(WikiPage.allowed(link.replace(path: '/redirect')), isFalse);
    expect(
      WikiPage.allowed(link.replace(query: '${link.query}&go=1')),
      isFalse,
    );
    expect(WikiPage.allowed(link.replace(userInfo: 'demo')), isFalse);
  });

  test('全新环境断网可读资料，联网后远端优先，清理 HTTP 缓存不丢失图鉴', () async {
    final store = MemoryDocuments();
    final feeds = SampleFeeds()..offline = true;
    final api = DeadlockApi(
      ResourceCache(store, GameDocuments(feeds)),
      wiki: book,
    );
    final heroes = await api.heroes().open().last;
    expect(heroes.value[72]?.name, '比利');
    expect(heroes.failure?.kind, FailureKind.offline);
    final items = await api.items().open().last;
    expect(items.value.byName['upgrade_ricochet']?.name, '跳弹射击');
    expect(store.values, isEmpty);
    feeds.offline = false;
    final network = await api.items().open().last;
    expect(network.failure, isNull);
    expect(network.value.shop, hasLength(2));
    expect(await api.items().open().toList(), hasLength(1));
    await api.clearCache();
    feeds.offline = true;
    expect((await api.items().open().last).value.shop.length, greaterThan(90));
    expect(book.page('hero/72')?.title, 'Billy');
  });

  test('缺少图鉴文件时不新建空数据库', () {
    final missing = File('build/no-wiki-$pid.sqlite');
    expect(WikiArchive.open(missing.absolute.path), isNull);
    expect(missing.existsSync(), isFalse);
  });
}
