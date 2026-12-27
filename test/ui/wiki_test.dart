import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas_storage/wiki_archive.dart';
import 'package:luma/src/deadlock/catalog_codec.dart';
import 'package:luma/src/desk/catalog_page.dart';
import 'package:luma/src/desk/hero_details.dart';
import 'package:luma/src/desk/item_details.dart';
import 'package:luma/src/desk/skill_card.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';
import '../support/gallery_host.dart';
import '../support/wiki_data.dart';

void main() {
  late WikiArchive wiki;
  late ItemCatalog catalog;
  setUpAll(() {
    wiki = WikiArchive.open('assets/wiki/atlas.sqlite')!;
    catalog = itemsFrom(jsonDecode(wiki.catalog('assets/items')!.body));
  });
  tearDownAll(() => wiki.close());

  Future<void> ready(WidgetTester tester) async {
    // 大型 JSON 在独立 isolate 解析，需要让真实事件队列处理完成通知。
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  Future<AtlasState> open(
    WidgetTester tester, {
    AppLanguage language = AppLanguage.zh,
  }) async {
    final docs = MemoryDocuments();
    seedGuide(docs, wiki);
    final desk = await openAtlas(
      tester,
      documents: docs,
      wiki: wiki,
      appearance: TestAppearanceRepository(
        value: Appearance(language: language),
      ),
    );
    await tester.runAsync(() => desk.api.items().open().last);
    desk.select(Section.catalog);
    await ready(tester);
    return desk;
  }

  BuildContext page(WidgetTester tester) =>
      tester.element(find.byType(CatalogPage));

  Future<void> show(WidgetTester tester, ItemEntry item) async {
    unawaited(showItem(page(tester), item, catalog: catalog));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: item.name);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('close-item')));
    await tester.pumpAndSettle();
  }

  testWidgets('用鼠标选取英雄特性和物品标题后可以用 Ctrl+C 复制', (tester) async {
    final desk = await open(tester);
    String? clipboard;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    Future<void> copy(Finder text, String expected) async {
      clipboard = null;
      final rect = tester.getRect(text);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.down(rect.topLeft + const Offset(1, 11));
      await mouse.moveBy(const Offset(30, 0));
      await mouse.moveTo(rect.topLeft + Offset(rect.width - 2, 11));
      await mouse.up();
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(clipboard, contains(expected));
      await mouse.removePointer();
    }

    await show(tester, catalog.byName['upgrade_ricochet']!);
    await copy(
      find.descendant(
        of: find.byKey(const Key('item-detail')),
        matching: find.text('跳弹射击'),
      ),
      '跳弹射击',
    );
    await close(tester);
    pushPage(page(tester), HeroDetails(desk.heroes[72]!));
    await ready(tester);
    expect(find.text('天生特性'), findsOneWidget);
    await copy(find.textContaining('轻击后摇'), '轻击后摇');
    expect(tester.takeException(), isNull);
  });

  testWidgets('比利的简介、武器、技能机制和强化分栏，窄屏改为一条纵向阅读流', (tester) async {
    final desk = await open(tester);
    pushPage(page(tester), HeroDetails(desk.heroes[72]!));
    await ready(tester);
    final card = find.byKey(const ValueKey('ability_punkgoat_ult'));
    Finder part(Finder target) => find.descendant(of: card, matching: target);
    final title = part(find.text('向下猛击'));
    final notes = part(find.text('机制说明'));
    expect(find.textContaining('用羊角'), findsOneWidget);
    for (final label in [
      '1 点升级',
      '2 点升级',
      '5 点升级',
      '近战伤害',
      '元灵伤害',
      '0.4秒',
      '轻近战 × 0.9',
      '元灵力量 × 1.1',
    ]) {
      expect(part(find.text(label)), findsOneWidget, reason: label);
    }
    expect(
      tester.getTopLeft(notes).dx,
      greaterThan(tester.getTopRight(title).dx),
    );
    await tester.tap(find.text('主武器'));
    await tester.pumpAndSettle();
    expect(find.text('朋克摇滚羊'), findsOneWidget);
    expect(find.text('含换弹秒伤'), findsOneWidget);
    expect(find.textContaining('八个方向'), findsOneWidget);
    await tester.tap(find.text('属性成长'));
    await tester.pumpAndSettle();
    expect(find.text('每次标准升级'), findsOneWidget);
    expect(find.text('含换弹秒伤'), findsNothing);
    await tester.tap(find.text('属性成长'));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(460, 810);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(notes).dy,
      greaterThan(tester.getBottomLeft(title).dy),
    );
    await tester.ensureVisible(part(find.textContaining('被定身')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('图鉴通过机制找到物品，通过技能名和武器名找到英雄', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('item-search')), '额外暴击伤害');
    await tester.pumpAndSettle();
    expect(find.text('跳弹射击'), findsOneWidget);
    await tester.tap(find.text('英雄').hitTestable().first);
    await tester.pumpAndSettle();
    for (final term in ['向下猛击', '朋克摇滚羊', '轻击后摇', 'Billy']) {
      await tester.enterText(find.byType(TextField).hitTestable().first, term);
      await tester.pumpAndSettle();
      expect(find.text('比利'), findsOneWidget, reason: term);
      expect(find.text('炽焱'), findsNothing);
    }
  });

  testWidgets('物品标签、例外机制、变体与来源弹窗，空白说明由中文图鉴补齐', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('item-search')), '跳弹射击');
    await tester.pumpAndSettle();
    final id = catalog.byName['upgrade_ricochet']!.id;
    await tester.tap(find.byKey(ValueKey('item-$id')));
    await tester.pumpAndSettle();
    expect(find.textContaining('命中建筑'), findsOneWidget);
    expect(find.text('敌方建筑'), findsNothing);
    expect(find.text('敌方英雄'), findsOneWidget);
    expect(find.text('65%'), findsOneWidget);
    await tester.tap(find.byTooltip('资料与许可'));
    await tester.pumpAndSettle();
    expect(find.text('CC BY-NC-SA 4.0'), findsOneWidget);
    await tester.tap(find.text('查看原文'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsOneWidget);
    expect(
      tester.widget<SelectableText>(find.byType(SelectableText)).data,
      wiki.page('upgrade_ricochet')!.original.toString(),
    );
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('关闭').hitTestable().last);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('增强物品').hitTestable().last);
    await tester.pumpAndSettle();
    expect(find.text('65% → 80%'), findsOneWidget);
    expect(find.text('65%'), findsNothing);
    await close(tester);
    await show(tester, catalog.byName['upgrade_hand_warmers']!);
    expect(find.textContaining('免疫射速降低'), findsOneWidget);
    await close(tester);
    await show(tester, catalog.byName['ability_punkgoat_ult']!);
    expect(find.text('击飞时长'), findsOneWidget);
    expect(find.textContaining('被定身'), findsOneWidget);
    await close(tester);
  });

  testWidgets('短注释和单独的适用对象都跟在效果下方，详细机制保留左右分栏', (tester) async {
    await open(tester);
    for (final (item, label) in [
      ('upgrade_pristine_emblem', '适用对象'),
      ('upgrade_headshot_booster', '机制说明'),
    ]) {
      await show(tester, catalog.byName[item]!);
      expect(
        tester.getTopLeft(find.text(label)).dy,
        greaterThan(tester.getBottomLeft(find.text('被动效果')).dy),
      );
      await close(tester);
    }
    await show(tester, catalog.byName['upgrade_ricochet']!);
    expect(
      tester.getTopLeft(find.text('机制说明')).dx,
      greaterThan(tester.getTopRight(find.text('被动效果')).dx),
    );
    await close(tester);
  });

  testWidgets('窄窗放大字体保留物品合成跳转和返回，长说明可以完整滚动', (tester) async {
    await open(tester);
    tester.view.physicalSize = const Size(340, 420);
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    final base = catalog.byName['upgrade_clip_size']!;
    final next = catalog
        .upgradesTo(base.key)
        .where((e) => e.kind == ItemKind.standard)
        .first;
    await show(tester, base);
    final target = find.byKey(ValueKey('related-${next.id}'));
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(find.byTooltip('上一件物品'), findsOneWidget);
    await tester.tap(find.byTooltip('上一件物品'));
    await tester.pumpAndSettle();
    expect(find.textContaining('扩大弹匣'), findsOneWidget);
    await close(tester);
    await show(tester, catalog.byName['upgrade_ricochet']!);
    final last = find.textContaining('额外暴击伤害');
    await tester.ensureVisible(last);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(last).dy, lessThanOrEqualTo(420));
    await close(tester);
    expect(tester.takeException(), isNull);
  });

  if (const bool.fromEnvironment('ATLAS_VERIFY_CATALOG')) {
    for (final locale in AppLanguage.values) {
      testWidgets('逐条展示发布包内所有英雄技能和物品，检查极限布局 ${locale.name}', (tester) async {
        final desk = await open(tester, language: locale);
        catalog = (await tester.runAsync(
          () async => (await desk.api.items().open().last).value,
        ))!;
        expect(desk.heroes.length, greaterThanOrEqualTo(44));
        expect(desk.heroes[72]!.name, locale.pick('比利', 'Billy'));
        tester.view.physicalSize = const Size(340, 440);
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpAndSettle();
        for (final hero in desk.heroes.values) {
          pushPage(page(tester), HeroDetails(hero));
          await ready(tester);
          final scroll = tester.state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(ReadingPage),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          scroll.position.jumpTo(scroll.position.maxScrollExtent);
          await tester.pumpAndSettle();
          expect(find.byType(SkillCard), findsWidgets, reason: hero.name);
          await tester.tap(find.byTooltip(locale.pick('返回', 'Back')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: hero.name);
        }
        var count = 0;
        for (final item in catalog.byName.values.where(
          (v) => v.kind != null || v.isAbility || wiki.page(v.key) != null,
        )) {
          await show(tester, item);
          await close(tester);
          count++;
        }
        expect(count, greaterThanOrEqualTo(418));
      }, timeout: const Timeout(Duration(minutes: 5)));
    }
  }
}
