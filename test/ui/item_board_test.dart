import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/desk/item_board.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';

class _Shop extends SampleFeeds {
  @override
  Object sample(Uri uri) {
    if (!uri.path.endsWith('/assets/items')) return super.sample(uri);
    return [
      for (var i = 0; i < 126; i++)
        {
          'id': i + 1,
          'type': 'upgrade',
          'shopable': true,
          'name': '装备$i',
          'class_name': 'sample_$i',
          if (i == 0) 'shop_image_webp': 'https://assets-bucket.deadlock-api.com/assets-api-res/images/items/sample.webp',
          'item_slot_type': ['weapon', 'spirit', 'vitality'][i % 3],
          'item_tier': i < 3
              ? 1
              : i < 6
              ? 2
              : 3,
          'cost': i < 3
              ? 800
              : i < 6
              ? 1600
              : 3200,
          if (i == 3) ...{
            'is_active_item': true,
            'component_items': ['sample_0'],
            'description': {'desc': '开启后提升射速。'},
            'properties': {
              'Ammo': {
                'value': 20,
                'label': '最大弹药量',
                'postfix': '%',
                'prefix': '{s:sign}',
              },
              'Power': {'value': 45, 'label': '最高武器伤害', 'postfix': '%'},
              'Time': {'value': 2.5, 'label': '达到上限时间', 'postfix': '秒'},
              'AbilityCooldown': {'value': 12, 'label': '冷却时间', 'postfix': '秒'},
            },
            'tooltip_sections': [
              {
                'section_type': 'innate',
                'section_attributes': [
                  {
                    'properties': ['Ammo'],
                  },
                ],
              },
              {
                'section_type': 'passive',
                'section_attributes': [
                  {
                    'loc_string': '命中时叠加。',
                    'important_properties': ['Power', 'Time'],
                  },
                ],
              },
              {
                'section_type': 'active',
                'section_attributes': [
                  {
                    'loc_string': '开启后提升射速。',
                    'properties': ['AbilityCooldown'],
                  },
                ],
              },
            ],
          },
        },
    ];
  }
}

Future<_Shop> _open(WidgetTester tester) async {
  final feeds = _Shop();
  final desk = await openAtlas(tester, sample: feeds);
  desk.select(Section.catalog);
  await tester.pumpAndSettle();
  return feeds;
}

void main() {
  testWidgets('切换物品类型和数量时搜索框的位置、大小与搜索词保持不变', (tester) async {
    await _open(tester);
    final search = find.byKey(const Key('item-search'));
    final initial = tester.getRect(search);
    await tester.enterText(search, '装备');
    await tester.pumpAndSettle();
    for (final kind in ['传说物品', '圣诞特供', '异化物品', '增强物品', '普通物品']) {
      await tester.tap(find.text(kind));
      await tester.pump(const Duration(milliseconds: 70));
      expect(tester.getRect(search), initial);
      await tester.pumpAndSettle();
      expect(tester.getRect(search), initial);
      expect(tester.widget<TextField>(search).controller!.text, '装备');
    }
    expect(find.text('126 件'), findsOneWidget);
    tester.view.physicalSize = const Size(850, 695);
    await tester.pumpAndSettle();
    final compact = tester.getRect(search);
    await tester.tap(find.byKey(const Key('item-kind')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('传说物品').hitTestable().last);
    await tester.pumpAndSettle();
    expect(tester.getRect(search), compact);
    expect(tester.takeException(), isNull);
  });

  testWidgets('放大字号后物品类型栏为标题留出空间，搜索框仍然固定', (tester) async {
    await _open(tester);
    tester.view.physicalSize = const Size(1700, 960);
    await tester.pumpAndSettle();
    final tab = find.text('圣诞特供');
    final normal = tester.getSize(tab);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.getSize(tab).width, greaterThan(normal.width * 1.35));
    final search = find.byKey(const Key('item-search'));
    final before = tester.getRect(search);
    await tester.tap(tab);
    await tester.pumpAndSettle();
    expect(tester.getRect(search), before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('同一魂价三列对齐，按行加载，点击分类可独看并恢复，切换阶级不重新联网', (tester) async {
    final feeds = await _open(tester);
    expect(find.text('126 件'), findsOneWidget);
    expect(find.text('装备99'), findsNothing);
    Offset tile(int id) => tester.getCenter(find.byKey(ValueKey('item-$id')));
    expect(tile(1).dx, lessThan(tile(2).dx));
    expect(tile(2).dx, lessThan(tile(3).dx));
    expect(tile(1).dy, tile(3).dy);
    expect(tile(4).dy, greaterThan(tile(1).dy));
    expect(tester.getCenter(find.text('800')).dy, lessThan(tile(1).dy));
    expect(
      tester.getCenter(find.text('1,600')).dy,
      inExclusiveRange(tile(1).dy, tile(4).dy),
    );
    final spirit = find.byKey(const ValueKey('item-lane-元灵'));
    await tester.tap(spirit);
    await tester.pumpAndSettle();
    expect(find.text('42 件'), findsOneWidget);
    expect(find.text('装备0'), findsNothing);
    expect(find.text('装备1'), findsOneWidget);
    await tester.tap(spirit);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('item-tier')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('T2').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('3 件'), findsOneWidget);
    expect(find.text('装备0'), findsNothing);
    expect(find.text('装备4'), findsOneWidget);
    expect(feeds.paths.where((s) => s.endsWith('/assets/items')), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('宽屏的同价三类各排四件，缩放后不重复请求物品', (tester) async {
    final feeds = await _open(tester);
    final image = find.descendant(
      of: find.byKey(const ValueKey('item-1')),
      matching: find.byType(Image),
    );
    Future<Object> imageKey() =>
        tester.widget<Image>(image).image.obtainKey(ImageConfiguration.empty);
    final before = await imageKey();
    final initialSize = tester.getSize(image);
    tester.view.physicalSize = const Size(1580, 940);
    await tester.pumpAndSettle();
    expect(tester.getSize(image).width, greaterThan(initialSize.width));
    expect(await imageKey(), before);
    final heading = tester.getCenter(find.text('3,200'));
    final names = find.textContaining(RegExp(r'^装备[0-9]+$'));
    final visibleRows = <int, List<double>>{};
    for (final element in names.evaluate()) {
      final box = element.renderObject! as RenderBox;
      final center = box.localToGlobal(box.size.center(Offset.zero));
      if (center.dy > heading.dy) {
        (visibleRows[center.dy.round()] ??= []).add(center.dx);
      }
    }
    final row = visibleRows[(visibleRows.keys.toList()..sort()).first]!;
    expect(row, hasLength(12));
    final board = tester.getRect(find.byType(ItemBoard));
    for (var lane = 0; lane < 3; lane++) {
      final start = board.left + board.width * lane / 3;
      final end = start + board.width / 3;
      expect(row.where((x) => x >= start && x < end), hasLength(4));
    }
    expect(feeds.paths.where((s) => s.endsWith('/assets/items')), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('搜索属性和效果，详情区分基础、主动、被动，合成在同一层来回切换', (tester) async {
    await _open(tester);
    for (final term in ['冷却时间', '叠加', '开启后']) {
      await tester.enterText(find.byKey(const Key('item-search')), term);
      await tester.pumpAndSettle();
      expect(find.text('1 件'), findsOneWidget);
    }
    await tester.tap(find.text('装备3'));
    await tester.pumpAndSettle();
    for (final text in [
      '基础属性',
      '+20%',
      '被动效果',
      '45%',
      '2.5秒',
      '主动效果',
      '12秒',
      '开启后提升射速。',
      '合成材料',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    for (final hidden in ['常用英雄', '模拟出装', '资料来自', '数据来源']) {
      expect(
        find.descendant(
          of: find.byKey(const Key('item-detail')),
          matching: find.textContaining(hidden),
        ),
        findsNothing,
      );
    }
    final related = find.byKey(const ValueKey('related-1'));
    await tester.ensureVisible(related);
    await tester.pumpAndSettle();
    await tester.tap(related);
    await tester.pumpAndSettle();
    expect(find.text('可升级为'), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    expect(find.byKey(const Key('item-detail')), findsOneWidget);
    expect(
      tester.getRect(find.byType(ItemBoard)).right,
      lessThan(tester.getRect(find.byKey(const Key('item-detail'))).left),
    );
    await tester.tap(find.byTooltip('上一件物品'));
    await tester.pumpAndSettle();
    expect(find.text('合成材料'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('窗口缩放、放大字体、滚动到最后一个物品及小窗打开长卡片', (tester) async {
    await _open(tester);
    for (final width in [1600, 1170, 1090, 868, 800, 665, 462, 340]) {
      tester.view.physicalSize = Size(
        width.toDouble(),
        width == 340 ? 360 : 680,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'width=$width');
    }
    final list = find.descendant(
      of: find.byType(ItemBoard),
      matching: find.byType(ListView),
    );
    final scroll = find
        .descendant(of: list, matching: find.byType(Scrollable))
        .first;
    final target = find.byKey(const ValueKey('item-100'));
    await tester.scrollUntilVisible(
      target,
      325,
      scrollable: scroll,
      maxScrolls: 60,
    );
    await tester.pumpAndSettle();
    expect(target.hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('搜索物品'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('item-search')), '最高武器伤害');
    await tester.pumpAndSettle();
    final tile = find.byKey(const ValueKey('item-4'));
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('合成材料'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('close-item')).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
