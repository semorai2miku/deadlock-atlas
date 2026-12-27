import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/codec.dart';
import 'package:luma/src/l10n/language.dart';

import '../support/sample_feeds.dart';

class _BilingualFeeds extends SampleFeeds {
  @override
  Object sample(Uri uri) {
    if (uri.path.endsWith('/assets/heroes')) {
      return [
        {
          'id': 72,
          'name': uri.queryParameters['language'] == 'english' ? 'Billy' : '比利',
          'starting_stats': {
            'max_health': {'value': 765},
          },
        },
      ];
    }
    if (uri.path.endsWith('/assets/items')) {
      return [
        {
          'id': 7,
          'class_name': 'upgrade_hand_warmers',
          'type': 'upgrade',
          'name': 'upgrade_hand_warmers',
          'shopable': true,
          'item_tier': 1,
        },
      ];
    }
    return super.sample(uri);
  }
}

class _MigratingItems extends SampleFeeds {
  String? receivedTag;
  @override
  Future<DocumentResponse> fetch(PublicResource resource, {String? etag}) {
    receivedTag = etag;
    return super.fetch(resource, etag: etag);
  }
}

void main() {
  test('按语言隔离目录缓存，在途查询保留原语言，英文不套用中文物品暂译', () async {
    final feeds = _BilingualFeeds();
    final api = DeadlockApi(
      ResourceCache(MemoryDocuments(), GameDocuments(feeds)),
    );
    final heroes = api.heroes(), items = api.items();
    api.useLanguage(AppLanguage.en);
    expect(api.items().identity, isNot(items.identity));
    expect((await api.heroes().open().last).value[72]!.name, 'Billy');
    expect((await heroes.open().last).value[72]!.name, '比利');
    expect((await items.open().last).value.byId[7]!.name, '暖手宝');
    expect((await api.items().open().last).value.byId[7]!.name, 'Hand Warmers');
    expect(feeds.requests, hasLength(4));
    api.useLanguage(AppLanguage.zh);
    expect(
      (await api.heroes().open().last).value[72]!.stats.first.label,
      '最大生命',
    );
    api.useLanguage(AppLanguage.en);
    expect(
      (await api.heroes().open().last).value[72]!.stats.first.label,
      'Max health',
    );
    expect(feeds.requests, hasLength(4));
  });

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
  test('图鉴区分速度、距离与百分比，变化值与旧缓存也显示一致的单位', () {
    final item = itemsFrom([
      {
        'id': 42,
        'type': 'upgrade',
        'name': '测试光环',
        'class_name': 'sample_aura',
        'stats': [
          {'label': '疾跑速度', 'value': '+1.5米'},
          {'label': '移动速度', 'value': '+2.25米/秒'},
          {'label': '移动速度', 'value': '+12%'},
          {'label': '半径', 'value': '35米'},
          {'label': '道具使用移动速度损失', 'value': '-1.5米'},
        ],
        'enhanced': [
          {'label': '移动速度', 'value': '2米 → 3米', 'detail': '变化 +1米'},
        ],
      },
    ]).byId[42]!;
    expect(item.stats.map((line) => line.value), [
      '+1.5米/秒',
      '+2.25米/秒',
      '+12%',
      '35米',
      '-1.5米/秒',
    ]);
    expect(item.enhanced.single.value, '2米/秒 → 3米/秒');
    expect(item.enhanced.single.detail, '变化 +1米/秒');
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
  test('属性与文字按基础、被动、主动分组，过滤计时占位符和内部标记', () {
    final item = catalogOf([
      {
        'id': 1,
        'class_name': 'sample',
        'type': 'upgrade',
        'name': '样品',
        'shopable': true,
        'is_active_item': true,
        'description': {'desc': '攻击有几率触发电击。'},
        'properties': {
          'Resist': {'value': -12, 'label': '子弹抗性', 'postfix': '%'},
          'Power': {'value': 45, 'label': '额外伤害', 'postfix': '%'},
          'RequiredTime': {
            'value': 2.5,
            'label': '触发时间',
            'tooltip_section': 'passive',
          },
          'AbilityCooldown': {'value': 20, 'label': '冷却', 'postfix': '秒'},
          'AbilityCooldownBetweenCharge': {'value': -1, 'label': '充能冷却'},
          'SkipFrames': {'value': 6, 'provided_property_type': 'ANIMATION'},
        },
        'tooltip_sections': [
          {
            'section_type': 'innate',
            'section_attributes': [
              {
                'properties': ['Resist'],
              },
            ],
          },
          {
            'section_type': 'passive',
            'section_attributes': [
              {
                'important_properties': ['Power'],
                'loc_string': '攻击有几率触发电击。',
              },
            ],
          },
          {
            'section_type': 'active',
            'section_attributes': [
              {
                'properties': ['AbilityCooldown'],
                'loc_string': '为友军提供加速效果。',
              },
            ],
          },
        ],
      },
    ]).shop.single;
    expect(item.sections.map((s) => s.type), [
      ItemSectionType.innate,
      ItemSectionType.passive,
      ItemSectionType.active,
    ]);
    expect(item.sections.first.stats.single.value, '-12%');
    expect(item.sections[1].stats.map((s) => s.value), ['45%', '2.5秒']);
    expect(item.sections[1].effects.single, '攻击有几率触发电击。');
    expect(item.sections[2].stats.single.value, '20秒');
    expect(item.sections[2].effects.single, '为友军提供加速效果。');
    expect(item.stats, hasLength(4));
    expect(item.effects, hasLength(2));
    expect(item.matches('电击'), isTrue);
  });

  test('旧快照离线仍能阅读，升级只重取物品正文且不会被旧 ETag 拦截', () async {
    final feeds = _MigratingItems()..offline = true;
    final store = MemoryDocuments();
    final query = DeadlockApi(ResourceCache(store, GameDocuments(feeds)))
        .items();
    const lifetime = Duration(hours: 2);
    final now = DateTime.now().toUtc();
    final body = jsonEncode([
      {
        'id': 2,
        'type': 'upgrade',
        'shopable': true,
        'class_name': 'mod2',
        'name': '弹匣',
        'stats': [
          {'label': '弹药', 'value': '30%'},
          {'label': '充能冷却', 'value': '-1秒'},
        ],
      },
    ]);
    await store.write(
      query.resource.key,
      CachedDocument(
        body: body,
        checkedAt: now,
        expiresAt: now.add(lifetime),
        lifetime: lifetime,
        etag: '"legacy-v1"',
      ),
    );
    final legacy = await query.open().last;
    expect(legacy.value.shop.single.stats.single.value, '30%');
    expect(legacy.value.legacy, isTrue);
    expect(feeds.receivedTag, isNull);
    await query.open().last;
    expect(feeds.requests, hasLength(1));
    feeds.offline = false;
    final next = await query.open(force: true).last;
    expect(next.value.legacy, isFalse);
    expect(next.value.shop, hasLength(2));
    expect(feeds.receivedTag, isNull);
    await query.open().last;
    expect(feeds.requests, hasLength(2));
    expect(store.values, hasLength(1));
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
