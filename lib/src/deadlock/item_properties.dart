import 'package:luma/src/deadlock/json_fields.dart';
import 'package:luma/src/deadlock/winter_items.dart';
import 'package:luma/src/l10n/language.dart';

/// 简体中文资源中仍有少量回退到英文的词条，读取旧缓存时也需要转换。
String localizeTooltip(String text, [AppLanguage language = AppLanguage.zh]) {
  if (language == AppLanguage.en) return text;
  if (!_latin.hasMatch(text)) return text;
  return _missing[text] ??
      text
          .replaceAll('bonus move speed', '额外移动速度')
          .replaceAll('bonus sprint speed', '额外冲刺速度')
          .replaceAll('slow resistance', '减速抗性');
}

final _latin = RegExp(r'[a-zA-Z]{2}');
const _missing = {
  'While channeling, restore health over time to you and any allies nearby.You can dash and melee without breaking the channel.':
      '引导期间持续为自己和附近的友军恢复生命。冲刺和近战攻击不会打断引导。',
  'Buff Gun Range Percent': '武器射程加成',
  'Move Speed Reduction': '移速降低',
  'Weapon Recoil Reduction': '武器后坐力降低',
  'Flame Dash Jump Bonus': '火焰冲刺跳跃加成',
  'Channel Slow Percent': '引导时减速',
  'Move While Shooting Speed Penalty Reduction Percent': '射击时减速惩罚降低',
  'Move While Zoomed Speed Penalty Reduction Percent': '开镜时减速惩罚降低',
  'Spin Slow Percent': '旋转减速',
  'Cat Form Damage Dealt Reduction': '猫形态造成的伤害降低',
  'Air Speed Max': '最大空中速度',
  'Skip Frames': '跳帧数',
  'Grab Range': '抓取距离',
  'Ally Outgoing Damage Percent': '友军输出伤害',
  'Max Bounces': '最大弹跳次数',
  'Puddle Slide Buff': '滑行加成',
  'Friction Percentage': '摩擦系数',
  'Punch Roll Slow': '翻滚减速',
  'Punch Friendly Air Control': '友军空中控制力',
  'Enemy Dash Slow Percent': '敌方冲刺减速',
  'Bonus Sprint Acceleration': '冲刺加速度加成',
  'Life Threshold': '生命值阈值',
  'Cooldown On Miss': '未命中时冷却',
  'Dot Multipler Troopers': '对小兵持续伤害倍率',
  'Heal Amp Regen Percent': '生命恢复增幅',
  'Stacking Tech Radius Multiplier': '每层技能半径倍率',
  'Minimum Damage': '最低伤害',
  'Model Scale Growth': '体型增长',
  'DPSIncrease': '每秒伤害提升',
  'Damage Pct Vs Non Heroes': '对非英雄单位伤害',
  'Bonus Buffs Per Gold': '每点魂魄的额外增益',
  'Damage Slow Percent': '伤害减速',
  'Headshot Resist': '爆头抗性',
  'Slide Turn Scale': '滑行转向倍率',
  'Crouch Move Speed Bonus': '蹲伏移速加成',
  'Heavy Melee Dash Slow Percent': '近战重击冲刺减速',
  'Dash Distance Percent': '冲刺距离',
  'Air Dash Distance Percent': '空中冲刺距离',
};

/// 去掉行内图标留下的换行，保留句末换行和段落。
String effectText(Object? value, [AppLanguage language = AppLanguage.zh]) =>
    language == AppLanguage.en
    ? plain(value).replaceAll(RegExp(r'\s+'), ' ')
    : localizeTooltip(
        plain(value)
            .replaceAllMapped(
              RegExp(r'([^\n。！？：；])\n(?=[^\n])'),
              (match) => match[1]!,
            )
            .replaceAll(RegExp(r'（\s*(?:a b i l i t y\d+\s*)?）'), ''),
      );

/// 属性以可显示的字段裁剪入库，去除模型、图标 SVG 与未使用的引擎参数。
Json itemProperties(Json item, {AppLanguage language = AppLanguage.zh}) {
  final properties = fields(item['properties']);
  final ability = item['type'] == 'ability';
  final description = fields(item['description']);
  final desc = effectText(description['desc'], language);
  final primary = item['is_active_item'] == true ? 'active' : 'passive';
  final details = <String, String>{};
  final selected = <String, String?>{};
  final attributes = <String, List<Json>>{};
  String? scope(Object? value) => switch (value) {
    'active' => 'active',
    'passive' => 'passive',
    'innate' => 'innate',
    _ => null,
  };
  final important = <String>{
    'AbilityCooldown',
    'AbilityDuration',
    'AbilityCastRange',
    'AbilityCharges',
    'AbilityCooldownBetweenCharge',
    'AbilityChannelTime',
    'AbilityCastDelay',
  };
  void register(Object? list, [String? section]) {
    if (list is! List) return;
    for (final name in list) {
      if (name is String) selected[name] ??= section;
      if (name is Json) {
        for (final key in [
          'important_property',
          'status_effect_value',
          'property',
          'name',
        ]) {
          if (name[key] case final String value) selected[value] ??= section;
        }
      }
    }
  }

  void readBlock(Json block, [String? section]) {
    final text = effectText(block['loc_string'], language);
    if (text.isNotEmpty && !text.startsWith('#') && text.length > 3) {
      section ??= primary;
      details[text] = section;
    }
    for (final key in [
      'properties',
      'elevated_properties',
      'important_properties',
      'basic_properties',
    ]) {
      register(block[key], section);
    }
  }

  for (final section in rows(item['tooltip_sections'] ?? [])) {
    for (final block in rows(section['section_attributes'] ?? [])) {
      readBlock(block, scope(section['section_type']));
    }
  }
  if (ability) {
    for (final section in rows(
      fields(item['tooltip_details'])['info_sections'] ?? [],
    )) {
      readBlock(section);
      for (final block in rows(section['properties_block'] ?? [])) {
        register(block['properties']);
      }
    }
  }
  if (desc.isNotEmpty) details[desc] ??= primary;
  // 优先遵循游戏提示框。额外的内部标记、动画帧数等不作为装备属性展示。
  final listed = selected.isNotEmpty;
  for (final MapEntry(:key, :value) in properties.entries) {
    final prop = fields(value);
    final section = scope(prop['tooltip_section']);
    if (section != null ||
        ((ability || !listed) &&
            (prop['provided_property_type'] != null ||
                (prop['label'] != null && !important.contains(key))))) {
      selected[key] ??= section;
    }
  }

  for (final key in {...important, ...selected.keys}) {
    if (!properties.containsKey(key)) continue;
    final property = fields(properties[key]);
    final raw = property['value'];
    final number = _numeric(raw);
    if (raw == null ||
        raw == '' ||
        number == 0 ||
        (important.contains(key) && number != null && number < 0) ||
        property['disable_value'] == true) {
      continue;
    }
    if (!selected.containsKey(key)) {
      if (key == 'AbilityCharges' && number == 1) continue;
      if (!ability &&
          item['is_active_item'] != true &&
          key != 'AbilityCooldown') {
        continue;
      }
      if (!ability && key == 'AbilityCastDelay') continue;
    }
    final label = _label(property, key, language);
    if (label.isEmpty) continue;
    final unit = _unit(property, key, language);
    final note = <String>[];
    if (property['street_brawl_value'] case final brawl?) {
      note.add('${language.pick('乱斗', 'Brawl')} ${_format(brawl, unit)}');
    }
    final scaling = fields(property['scale_function']);
    if (scaling['stat_scale'] case final num scale when scale != 0) {
      final factor = switch (scaling['specific_stat_scale_type']) {
        'ETechPower' => language.pick('元灵力量', 'Spirit Power'),
        'EWeaponPower' => language.pick('武器伤害', 'Weapon Damage'),
        'EMaxHealth' => language.pick('最大生命', 'Max Health'),
        _ => '',
      };
      if (factor.isNotEmpty) note.add('$factor × ${_digits(scale)}');
    }
    final attr = _format(
      raw,
      unit,
      sign: plain(property['prefix']).contains('sign'),
    );
    if (attr.isEmpty) continue;
    final section =
        selected[key] ??
        scope(property['tooltip_section']) ??
        (important.contains(key) ? primary : 'innate');
    (attributes[ability ? 'skill' : section] ??= []).add({
      'key': key,
      'label': label,
      'value': attr,
      if (note.isNotEmpty) 'detail': note.join('  ·  '),
    });
  }

  List<Json> changes(Json upgrade, {bool skill = false}) {
    final result = <Json>[];
    for (final modifier in rows(upgrade['property_upgrades'] ?? [])) {
      final key = plain(modifier['name']);
      final prop = fields(properties[key]);
      final delta = modifier['bonus'];
      final bonus = _numeric(delta);
      if (key.isEmpty || delta == null || bonus == 0) continue;
      final base = _numeric(prop['value']);
      final label = _label(prop, key, language);
      final unit = _unit(prop, key, language);
      final formatted = _format(delta, unit, sign: true);
      if (label.isEmpty || formatted.isEmpty) continue;
      if (!skill && base != null && bonus != null) {
        result.add({
          'label': label,
          'value': '${_format(base, unit)} → ${_format(base + bonus, unit)}',
          'detail': '${language.pick('变化', 'Change')} $formatted',
        });
      } else {
        result.add({'label': label, 'value': formatted});
      }
    }
    return result;
  }

  final upgrades = rows(item['upgrades'] ?? []);
  final enhanced = ability
      ? <Json>[]
      : [for (final part in upgrades) ...changes(part)];
  final corrupted = changes(fields(item['corrupted_info']));
  final levels = <List<Json>>[];
  if (ability) {
    for (var n = 0; n < 3; n++) {
      final tier = localizeTooltip(
        plain(description['t${n + 1}_desc']),
        language,
      );
      final group = changes(upgrades.elementAtOrNull(n) ?? {}, skill: true);
      levels.add(
        tier.isEmpty
            ? group
            : [
                {'label': '', 'value': tier},
              ],
      );
    }
  }
  Json sectionData(String name) {
    final lines = details.keys.where((s) => details[s] == name).toList();
    return {'stats': ?attributes[name], if (lines.isNotEmpty) 'effects': lines};
  }

  return {
    'description': {'desc': desc},
    if (ability) ...{
      'stats': ?attributes['skill'],
      if (details.isNotEmpty)
        'effects': details.keys.where((s) => s != desc).toList(),
    } else
      'sections': {
        for (final name in {...attributes.keys, ...details.values})
          name: sectionData(name),
      },
    if (enhanced.isNotEmpty) 'enhanced': enhanced,
    if (corrupted.isNotEmpty) 'corrupted': corrupted,
    if (levels.any((list) => list.isNotEmpty)) 'levels': levels,
  };
}

String _label(Json property, String key, AppLanguage language) {
  final raw = plain(property['label']);
  if (raw.isNotEmpty && !raw.startsWith('#')) {
    return localizeTooltip(raw, language);
  }
  final alt = plain(property['postvalue_label']);
  if (alt.isNotEmpty && !alt.startsWith('#')) {
    return localizeTooltip(alt, language);
  }
  final words = key.replaceAllMapped(
    RegExp(r'([a-z])([A-Z])'),
    (m) => '${m[1]} ${m[2]}',
  );
  if (language == AppLanguage.en) return _englishLabels[key] ?? words;
  return winterPropertyNames[key] ?? _common[key] ?? localizeTooltip(words);
}

const _englishLabels = {
  'AbilityCooldownBetweenCharge': 'Charge cooldown',
  'AbilityCharges': 'Charges',
  'AbilityCastDelay': 'Cast time',
  'TechPower': 'Spirit Power',
  'WeaponPower': 'Weapon Damage',
  'TechRadiusMultiplier': 'Ability radius',
  'TechRangeMultiplier': 'Ability range',
  'TechResist': 'Spirit Resist',
};

const _common = {
  'HealthThreshold': '生命值阈值',
  'DamageThresholdDuration': '伤害统计时长',
  'ChannelMoveSpeed': '引导时移速',
  'DazeMoveSpeed': '眩晕时移速',
  'AbilityCooldown': '冷却时间',
  'AbilityDuration': '持续时间',
  'AbilityCharges': '充能数',
  'AbilityCastRange': '施法距离',
  'AbilityChannelTime': '引导时间',
  'AbilityCooldownBetweenCharge': '充能冷却',
  'AbilityCastDelay': '施法延迟',
  'TechPower': '元灵力量',
  'WeaponPower': '武器伤害',
  'Damage': '伤害',
  'BonusHealth': '额外生命',
  'TechRadiusMultiplier': '技能半径',
  'TechRangeMultiplier': '技能距离',
  'SlowPercent': '减速比例',
  'BulletResist': '子弹抗性',
  'SpiritResist': '元灵抗性',
  'Radius': '半径',
};

String _unit(Json property, String key, AppLanguage language) {
  final unit = plain(property['postfix']);
  if (unit.isNotEmpty) return unit;
  if (key == 'HealthThreshold' ||
      key.endsWith('Percent') ||
      key.endsWith('Pct')) {
    return '%';
  }
  if (property['value'].toString().endsWith('m')) {
    return language.pick('米', 'm');
  }
  if (key.endsWith('Duration') ||
      key.endsWith('Cooldown') ||
      key.endsWith('Delay') ||
      key.endsWith('Time') ||
      key.endsWith('Window') ||
      key.endsWith('Lifetime')) {
    return language.pick('秒', 's');
  }
  return '';
}

final _scalar = RegExp(r'^([+-]?(?:\d+(?:\.\d+)?|\.\d+))(?:m|s|%)?$');
num? _numeric(Object? raw) {
  if (raw is num) return raw;
  if (raw is! String) return null;
  final match = _scalar.firstMatch(raw.trim());
  return match == null ? null : num.tryParse(match[1]!);
}

String _digits(num value) =>
    value.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '');
String _format(Object? raw, String unit, {bool sign = false}) {
  final n = _numeric(raw);
  if (n == null) return plain(raw);
  return '${sign && n > 0 ? '+' : ''}${_digits(n)}$unit';
}
