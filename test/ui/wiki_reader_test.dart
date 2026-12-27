import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/atlas_storage/wiki_archive.dart';
import 'package:luma/src/desk/catalog_page.dart';
import 'package:luma/src/desk/item_board.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';
import '../support/gallery_host.dart';
import '../support/wiki_data.dart';

void main() {
  final book = WikiArchive.open('assets/wiki/atlas.sqlite')!;
  tearDownAll(book.close);

  Future<void> ready(WidgetTester tester) async {
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Future<void> open(
    WidgetTester tester, {
    AppLanguage language = AppLanguage.zh,
    Future<WikiCheck> Function()? check,
  }) async {
    final docs = MemoryDocuments();
    seedGuide(docs, book);
    final desk = await openAtlas(
      tester,
      documents: docs,
      wiki: book,
      appearance: TestAppearanceRepository(
        value: Appearance(language: language),
      ),
      size: const Size(1320, 820),
      checkWiki: check,
    );
    await tester.runAsync(() => desk.api.items().open().last);
    desk.select(Section.catalog);
    await ready(tester);
  }

  Finder key(String id) => find.byKey(ValueKey(id));
  Future<void> tap(WidgetTester tester, String id) async {
    await tester.tap(key(id));
    await ready(tester);
  }

  testWidgets('英雄和物品同屏阅读，切栏保留选中项，清空搜索后当前英雄仍可见', (tester) async {
    await open(tester);
    final nav = Navigator.of(tester.element(find.byType(CatalogPage)));
    expect(nav.canPop(), isFalse);
    await tester.tap(find.text('扩容弹匣').hitTestable().first);
    await ready(tester);
    expect(key('item-detail'), findsOneWidget);
    expect(find.byType(ItemBoard), findsOneWidget);
    expect(nav.canPop(), isFalse);
    await tap(tester, 'wiki-heroes');
    await tester.enterText(key('wiki-hero-search'), '轻击后摇');
    await ready(tester);
    await tap(tester, 'wiki-hero-72');
    expect(find.text('天生特性'), findsOneWidget);
    await tester.enterText(key('wiki-hero-search'), '');
    await ready(tester);
    expect(key('wiki-hero-72').hitTestable(), findsOneWidget);
    await tester.tap(find.text('主武器'));
    await ready(tester);
    expect(find.text('朋克摇滚羊'), findsOneWidget);
    await tap(tester, 'wiki-items');
    expect(key('item-detail'), findsOneWidget);
    await tap(tester, 'wiki-heroes');
    expect(find.text('朋克摇滚羊'), findsOneWidget);
    expect(nav.canPop(), isFalse);
    await tap(tester, 'wiki-hero-close');
    expect(key('wiki-hero-reader'), findsNothing);
  });

  testWidgets('主题支持跨语言检索，目录在原位切换，独立保留不同章节的位置', (tester) async {
    await open(tester);
    await tap(tester, 'wiki-map');
    await tap(tester, 'field-guide');
    await tap(tester, 'wiki-topic-midboss');
    final title = key('wiki-article-title');
    expect(tester.widget<Text>(title).data, '中首领与复活水晶');
    await tap(tester, 'wiki-combat');
    await tester.enterText(key('wiki-topic-search'), 'PARRY');
    await ready(tester);
    expect(tester.widget<Text>(title).data, '近战与招架');
    await tester.tap(find.byTooltip('资料与许可'));
    await ready(tester);
    expect(find.text('轻击、重击与招架'), findsOneWidget);
    expect(find.text('近战伤害'), findsOneWidget);
    expect(find.text('Billy'), findsNothing);
    await tester.tap(find.text('关闭'));
    await ready(tester);
    await tap(tester, 'wiki-map');
    expect(tester.widget<Text>(title).data, '中首领与复活水晶');
    await tester.tap(find.byTooltip('资料与许可'));
    await ready(tester);
    expect(find.text('Midboss'), findsOneWidget);
    expect(find.text('Rejuvenator'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await ready(tester);
    await tap(tester, 'wiki-combat');
    expect(
      tester.widget<TextField>(key('wiki-topic-search')).controller!.text,
      'PARRY',
    );
    await tester.enterText(key('wiki-topic-search'), 'xxx444zzz');
    await ready(tester);
    expect(find.text('没有匹配的条目'), findsOneWidget);
    await tester.enterText(key('wiki-topic-search'), '');
    await ready(tester);
    await tap(tester, 'wiki-match');
    await tap(tester, 'wiki-topic-ranked');
    tester.view.physicalSize = const Size(340, 440);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await ready(tester);
    expect(key('wiki-topic-choose'), findsOneWidget);
    expect(tester.widget<Text>(title).data, '天梯与定级');
  });

  testWidgets('英文目录正文与手动刷新状态，等待期间不发第二个请求', (tester) async {
    var calls = 0;
    final done = Completer<WikiCheck>();
    await open(
      tester,
      language: AppLanguage.en,
      check: () {
        calls++;
        return done.future;
      },
    );
    await tap(tester, 'wiki-map');
    await tap(tester, 'field-guide');
    await tester.enterText(key('wiki-topic-search'), '复活水晶');
    await ready(tester);
    expect(find.textContaining('Killing Midboss'), findsOneWidget);
    expect(find.text('中首领与复活水晶'), findsNothing);
    await tester.tap(key('wiki-refresh'));
    await tester.pump();
    expect(tester.widget<IconButton>(key('wiki-refresh')).onPressed, isNull);
    expect(calls, 1);
    done.complete(WikiCheck.updated);
    await ready(tester);
    expect(find.text('WIKI updated'), findsOneWidget);
    await tap(tester, 'wiki-heroes');
    await tester.enterText(key('wiki-hero-search'), '比利');
    await ready(tester);
    await tap(tester, 'wiki-hero-72');
    expect(find.textContaining('Billy recovers'), findsOneWidget);
    expect(
      find.descendant(of: key('wiki-hero-reader'), matching: find.text('比利')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: key('wiki-hero-reader'),
        matching: find.text('Billy'),
      ),
      findsOneWidget,
    );
    expect(
      tester.widget<TextField>(key('wiki-hero-search')).controller!.text,
      '比利',
    );
  });
}
