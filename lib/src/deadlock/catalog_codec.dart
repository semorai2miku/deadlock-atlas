import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/deadlock/item_properties.dart';
import 'package:luma/src/deadlock/json_fields.dart';
import 'package:luma/src/deadlock/winter_items.dart';
import 'package:luma/src/l10n/language.dart';

String? picture(Object? value) {
  if (value is! String) return null;
  final uri = Uri.tryParse(value);
  return uri != null &&
          uri.scheme == 'https' &&
          uri.host == 'assets-bucket.deadlock-api.com' &&
          !uri.hasPort &&
          uri.userInfo.isEmpty &&
          uri.path.startsWith('/assets-api-res/images/')
      ? value
      : null;
}

Map<int, HeroEntry> englishHeroesFrom(Object? data) =>
    heroesFrom(data, language: AppLanguage.en);
Map<int, HeroEntry> heroesFrom(
  Object? data, {
  AppLanguage language = AppLanguage.zh,
}) {
  final heroes = <int, HeroEntry>{};
  for (final row in rows(data)) {
    final id = positive(row['id']);
    final images = fields(row['images']);
    final items = fields(row['items']);
    heroes[id] = HeroEntry(
      id: id,
      name: plain(row['name']),
      alias: plain(row['search_name']),
      icon: picture(images['icon_image_small_webp']),
      card: picture(images['icon_hero_card_webp']),
      weapon: items['weapon_primary'] is String
          ? items['weapon_primary'] as String
          : null,
      complexity: number(row['complexity']),
      stats: _heroLines(fields(row['starting_stats']), _starting, language),
      growth: _heroLines(
        fields(row['standard_level_up_upgrades']),
        _growth,
        language,
      ),
      skills: [
        for (var j = 1; j <= 4; j++)
          if (items['signature$j'] case final String name) name,
      ],
    );
  }
  if (heroes.isEmpty) throw const FormatException('英雄列表为空');
  return heroes;
}

const _starting = <String, (String, String, String)>{
  'max_health': ('最大生命', 'Max health', ''),
  'base_health_regen': ('生命恢复', 'Health regen', '/秒'),
  'max_move_speed': ('移动速度', 'Move speed', '米/秒'),
  'sprint_speed': ('冲刺额外速度', 'Bonus sprint speed', '米/秒'),
  'stamina': ('体力', 'Stamina', ''),
  'stamina_regen_per_second': ('体力恢复', 'Stamina recovery', '/秒'),
  'light_melee_damage': ('轻近战伤害', 'Light melee damage', ''),
  'heavy_melee_damage': ('重近战伤害', 'Heavy melee damage', ''),
  'ground_dash_distance_in_meters': ('地面冲刺距离', 'Ground dash distance', '米'),
  'air_dash_distance_in_meters': ('空中冲刺距离', 'Air dash distance', '米'),
};
const _growth = <String, (String, String, String)>{
  'MODIFIER_VALUE_BASE_HEALTH_FROM_LEVEL': ('生命值', 'Health', ''),
  'MODIFIER_VALUE_BASE_BULLET_DAMAGE_FROM_LEVEL': ('子弹伤害', 'Bullet damage', ''),
  'MODIFIER_VALUE_BASE_MELEE_DAMAGE_FROM_LEVEL': ('近战伤害', 'Melee damage', ''),
  'MODIFIER_VALUE_TECH_POWER': ('元灵力量', 'Spirit Power', ''),
  'MODIFIER_VALUE_TECH_RESIST': ('元灵抗性', 'Spirit Resist', '%'),
  'MODIFIER_VALUE_BULLET_ARMOR_DAMAGE_RESIST': ('子弹抗性', 'Bullet Resist', '%'),
  'MODIFIER_VALUE_OUT_OF_COMBAT_HEALTH_REGEN': (
    '脱战恢复',
    'Out-of-combat regen',
    '/秒',
  ),
};

List<PropertyLine> _heroLines(
  Json attributes,
  Map<String, (String, String, String)> labels,
  AppLanguage language,
) {
  final lines = <PropertyLine>[];
  for (final entry in labels.entries) {
    final field = attributes[entry.key];
    final value = field is num ? field : fields(field)['value'];
    if (value is! num || value == 0) continue;
    final text = value.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
    final unit = entry.value.$3;
    final suffix = language == AppLanguage.zh
        ? unit
        : switch (unit) {
            '米/秒' => ' m/s',
            '米' => ' m',
            '/秒' => '/s',
            _ => unit,
          };
    lines.add((
      label: language.pick(entry.value.$1, entry.value.$2),
      value: '$text$suffix',
      detail: '',
    ));
  }
  return lines;
}

List<Json> compactHeroes(Object? data) => [
  for (final row in rows(data))
    {
      ...pick(row, ['id', 'name', 'search_name', 'complexity']),
      'images': pick(fields(row['images']), [
        'icon_image_small_webp',
        'icon_hero_card_webp',
      ]),
      'items': pick(fields(row['items']), [
        'signature1',
        'signature2',
        'signature3',
        'signature4',
        'weapon_primary',
      ]),
      'starting_stats': pick(
        fields(row['starting_stats']),
        _starting.keys.toList(),
      ),
      'standard_level_up_upgrades': pick(
        fields(row['standard_level_up_upgrades']),
        _growth.keys.toList(),
      ),
    },
];

List<Json> compactItems(
  Object? data, {
  AppLanguage language = AppLanguage.zh,
}) => [
  for (final row in rows(data))
    if (row['type'] == 'weapon')
      {
        ...pick(row, ['class_name', 'type']),
        'weapon_info': pick(fields(row['weapon_info']), [
          'bullet_damage',
          'bullets',
          'cycle_time',
          'spins_up',
          'max_spin_cycle_time',
          'burst_shot_count',
          'intra_burst_cycle_time',
          'clip_size',
          'reload_duration',
          'bullet_speed',
          'damage_falloff_start_range',
          'damage_falloff_end_range',
          'crit_bonus_start',
        ]),
      }
    else if (row['type'] == 'upgrade' || row['type'] == 'ability')
      {
        ...pick(row, [
          'id',
          'name',
          'class_name',
          'type',
          'shopable',
          'disabled',
          'cost',
          'component_items',
          'item_tier',
          'shop_image_webp',
          'image_webp',
          'item_slot_type',
          'is_active_item',
        ]),
        ...itemProperties(row, language: language),
      },
];

List<String> _strings(Object? value) =>
    value is List ? value.whereType<String>().toList() : const [];

// 素材中部分移动速度沿用了距离单位。读入时统一新旧快照，
// 只补齐数值末尾的“米”，保留百分比、半径和已有的“米/秒”。
final _speedLabel = RegExp(r'(?:速度|移速)(?:加成|损失|限制)?$');
final _meters = RegExp(r'米(?= → |$)');

PropertyLine _propertyLine(Json entry, AppLanguage language) {
  final label = localizeTooltip(plain(entry['label']), language);
  final speed = _speedLabel.hasMatch(label);
  String read(String field) {
    final text = localizeTooltip(plain(entry[field]), language);
    return speed ? text.replaceAll(_meters, '米/秒') : text;
  }

  return (label: label, value: read('value'), detail: read('detail'));
}

List<PropertyLine> _lines(Object? value, AppLanguage language) =>
    rows(value ?? []).map((row) => _propertyLine(row, language)).toList();

List<ItemSection> _itemSections(
  Json row,
  Map<String, PropertyLine> index,
  AppLanguage language,
) {
  List<PropertyLine> statsOf(Json group) =>
      rows(group['stats'] ?? []).map((entry) {
        final line = _propertyLine(entry, language);
        if (entry['key'] case final String key) index[key] = line;
        return line;
      }).toList();

  final sections = fields(row['sections']);
  if (row['sections'] is Json) {
    return [
      for (final type in ItemSectionType.values)
        if (sections[type.name] case final Json section)
          (
            type: type,
            stats: statsOf(section),
            effects: _strings(section['effects'])
                .map((line) => localizeTooltip(line, language))
                .toList(),
          ),
    ];
  }

  // 旧缓存和英雄技能没有分组。离线时仍可查阅，不猜测属性的触发条件。
  final stats = statsOf(row)
    ..removeWhere(
      (line) =>
          line.label == language.pick('充能冷却', 'Charge cooldown') &&
          line.value == language.pick('-1秒', '-1s'),
    );
  final effects = <String>{
    effectText(fields(row['description'])['desc'], language),
    ..._strings(row['effects']).map((line) => effectText(line, language)),
  }..remove('');
  return [
    if (stats.isNotEmpty || effects.isNotEmpty)
      (type: ItemSectionType.legacy, stats: stats, effects: effects.toList()),
  ];
}

ItemCatalog englishItemsFrom(Object? data) =>
    itemsFrom(data, language: AppLanguage.en);
ItemCatalog itemsFrom(Object? data, {AppLanguage language = AppLanguage.zh}) {
  final entries = <ItemEntry>[];
  var legacy = false;
  final weapons = <String, WeaponStats>{};
  for (final row in rows(data)) {
    final key = plain(row['class_name']);
    if (row['type'] == 'weapon') {
      final stats = _weapon(fields(row['weapon_info']));
      if (stats != null && key.isNotEmpty) weapons[key] = stats;
      continue;
    }
    final rawName = plain(row['name']);
    final winter = winterNames[key];
    final lost = rawName == key || rawName.isEmpty;
    final translated = lost && winter != null;
    final name = translated
        ? language.pick(winter, winterEnglishNames[key] ?? rawName)
        : rawName;
    if (name.isEmpty || number(row['id']) == null) continue;
    final rank = number(row['item_tier']);
    final ability = row['type'] == 'ability';
    if (!ability && !row.containsKey('sections')) legacy = true;
    final replaced = temporaryItems[key];
    final available =
        row['type'] == 'upgrade' &&
        row['shopable'] == true &&
        row['disabled'] != true &&
        replaced == null &&
        (!lost || translated);
    final kind = !available
        ? null
        : winter != null
        ? ItemKind.holiday
        : rank == 5
        ? ItemKind.legendary
        : ItemKind.standard;
    final properties = <String, PropertyLine>{};
    final sections = _itemSections(row, properties, language);
    // 0.7.0 已保存触发分组，但技能尚未保存辨别同名数值的属性名。
    if (ability &&
        properties.isEmpty &&
        sections.any((s) => s.stats.isNotEmpty)) {
      legacy = true;
    }
    entries.add(
      ItemEntry(
        id: row['id'] as int,
        key: key,
        name: name,
        kind: kind,
        tier: rank,
        active: row['is_active_item'] == true,
        isAbility: ability,
        translated: translated,
        variantOf: replaced,
        image: picture(row['shop_image_webp'] ?? row['image_webp']),
        description: effectText(fields(row['description'])['desc'], language),
        category: switch (row['item_slot_type']) {
          'weapon' => '武器',
          'vitality' => '活力',
          'spirit' => '元灵',
          _ => ability ? '技能' : '装备',
        },
        cost: kind == ItemKind.standard ? number(row['cost']) : null,
        inShop: kind == ItemKind.standard,
        components: _strings(row['component_items']),
        sections: sections,
        properties: properties,
        enhanced: _lines(row['enhanced'], language),
        corrupted: _lines(row['corrupted'], language),
        skillLevels: [
          if (row['levels'] case final List<dynamic> levels)
            for (final tier in levels) _lines(tier, language),
        ],
      ),
    );
  }
  if (entries.isEmpty) throw const FormatException('装备列表为空');
  return ItemCatalog(entries, weapons: weapons, legacy: legacy);
}

WeaponStats? _weapon(Json row) {
  double? value(String name) => switch (row[name]) {
    final num v when v.isFinite => v.toDouble(),
    _ => null,
  };
  // 引擎射程与弹速采用英寸，玩家资料用米。
  double? metric(String name) {
    final distance = value(name);
    return distance == null ? null : distance * 0.0254;
  }

  final damage = value('bullet_damage');
  final cycle = value('cycle_time');
  if (cycle == null || cycle <= 0 || damage == null || damage <= 0) return null;
  final burst = number(row['burst_shot_count']) ?? 1;
  final pellets = number(row['bullets']) ?? 1;
  final peak = value('max_spin_cycle_time');
  return WeaponStats(
    damage: damage,
    cycle: cycle,
    spinCycle: row['spins_up'] == true && peak != null && peak > 0
        ? peak
        : null,
    pellets: pellets > 0 ? pellets : 1,
    burst: burst > 0 ? burst : 1,
    interval: burst <= 1 ? 0 : value('intra_burst_cycle_time') ?? 0,
    ammo: number(row['clip_size']),
    reload: value('reload_duration'),
    speed: metric('bullet_speed'),
    falloffStart: metric('damage_falloff_start_range'),
    falloffEnd: metric('damage_falloff_end_range'),
    critical: value('crit_bonus_start'),
  );
}
