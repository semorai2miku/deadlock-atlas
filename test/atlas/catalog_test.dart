import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/codec.dart';

import '../support/sample_feeds.dart';

void main() {
  test('并行打开多个入口时共享图鉴数据，清理缓存后重新获取', () async {
    final feeds = SampleFeeds();
    final api = DeadlockApi(
      ResourceCache(MemoryDocuments(), GameDocuments(feeds)),
    );
    final snapshots = await Future.wait([
      api.items().open().last,
      api.items().open().last,
    ]);
    expect(identical(snapshots.first.value, snapshots.last.value), isTrue);
    expect(feeds.paths, hasLength(1));
    await api.clearCache();
    final next = await api.items().open().last;
    expect(identical(next.value, snapshots.first.value), isFalse);
    expect(feeds.paths, hasLength(2));
  });
  ItemCatalog catalogOf(List<Map<String, Object?>> rows) => itemsFrom(
    jsonDecode(compactResponse(jsonEncode(rows), '/v1/assets/items', null)),
  );
  test('过滤已禁用、内部状态和未知代号，分类独立于名称语言', () {
    Map<String, Object?> item(
      int id,
      String key, {
      String? name,
      int tier = 1,
    }) => {
      'id': id,
      'name': name ?? key,
      'class_name': key,
      'type': 'upgrade',
      'item_tier': tier,
      'shopable': true,
      'cost': tier == 5 ? 9999 : 800,
    };
    final catalog = catalogOf([
      item(1, 'upgrade_mag', name: '弹匣'),
      item(2, 'upgrade_mark', name: '跃升之印', tier: 5),
      item(3, 'upgrade_hand_warmers'),
      item(4, 'upgrade_six_geese_a_laying_hatched'),
      item(5, 'upgrade_white_elephant_gift'),
      item(6, 'upgrade_temp'),
      {...item(7, 'disabled', name: '测试物品'), 'disabled': true},
      {...item(8, 'internal', name: '禁用'), 'shopable': false},
      item(9, 'upgrade_snow_boots', name: '本地化名称'),
    ]);
    expect(catalog.shop.single.id, 1);
    expect(
      catalog.ofKind(ItemKind.holiday).map((x) => x.id),
      unorderedEquals([3, 9]),
    );
    expect(catalog.ofKind(ItemKind.legendary).single.cost, isNull);
    expect(catalog.byId[3]!.name, '暖手宝');
    expect(catalog.byId[9]!.name, '本地化名称');
    expect(catalog.variantsOf('upgrade_white_elephant').single.id, 5);
  });
  test('增强与异化保留基础属性，可区分负修正与直接替换值', () {
    final catalog = catalogOf([
      {
        'id': 1,
        'class_name': 'upgrade_a',
        'type': 'upgrade',
        'name': '样本',
        'shopable': true,
        'properties': {
          'Ammo': {'value': '30', 'postfix': '%', 'label': '弹药'},
          'Range': {'value': '1.5m', 'label': '距离', 'postfix': '米'},
          'AbilityCooldown': {'value': 25, 'label': '冷却', 'postfix': '秒'},
        },
        'upgrades': [
          {
            'property_upgrades': [
              {'name': 'Ammo', 'bonus': '30'},
              {'name': 'Range', 'bonus': '2m'},
            ],
          },
        ],
        'corrupted_info': {
          'property_upgrades': [
            {'name': 'AbilityCooldown', 'bonus': '-10'},
          ],
        },
      },
    ]);
    final item = catalog.shop.single;
    expect(catalog.ofKind(ItemKind.enhanced).single, item);
    expect(catalog.ofKind(ItemKind.corrupted).single, item);
    expect(item.enhanced.first.value, '30% → 60%');
    expect(item.enhanced.last.value, '1.5米 → 3.5米');
    expect(item.corrupted.single.value, '25秒 → 15秒');
    expect(item.stats.any((row) => row.value == '30%'), isTrue);
    expect(item.matches('弹药'), isTrue);
  });
  test('武器射程使用米，连发和霰弹的秒伤分别计算', () {
    final catalog = catalogOf([
      {'id': 1, 'type': 'ability', 'class_name': 'skill', 'name': '技能'},
      {
        'class_name': 'burst',
        'type': 'weapon',
        'weapon_info': {
          'bullet_damage': 11.23,
          'bullets': 1,
          'burst_shot_count': 3,
          'intra_burst_cycle_time': 0.084,
          'cycle_time': 0.2625,
          'damage_falloff_start_range': 708.661,
          'damage_falloff_end_range': 2165.35,
        },
      },
      {
        'class_name': 'shotgun',
        'type': 'weapon',
        'weapon_info': {
          'bullet_damage': 3.78,
          'bullets': 9,
          'cycle_time': 0.63,
        },
      },
    ]);
    expect(catalog.weapons['burst']!.dps, closeTo(65.5, 0.05));
    expect(catalog.weapons['burst']!.falloffStart, closeTo(18, 0.01));
    expect(catalog.weapons['burst']!.falloffEnd, closeTo(55, 0.01));
    expect(catalog.weapons['shotgun']!.dps, closeTo(54, 0.01));
  });
}
