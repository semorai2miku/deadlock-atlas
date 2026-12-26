import 'package:luma/src/deadlock/json_fields.dart';
import 'package:luma/src/deadlock/winter_items.dart';

/// 属性以可显示的字段裁剪入库，去除模型、图标 SVG 与未使用的引擎参数。
Json itemProperties(Json item) {
  final properties = fields(item['properties']);
  final ability = item['type'] == 'ability';
  final description = fields(item['description']);
  final desc = plain(description['desc']);
  final details = <String>{};
  final selected = <String>{};
  final important = <String>{
    'AbilityCooldown',
    'AbilityDuration',
    'AbilityCastRange',
    'AbilityCharges',
    'AbilityCooldownBetweenCharge',
    'AbilityChannelTime',
    'AbilityCastDelay',
  };
  void register(Object? list) {
    if (list is! List) return;
    for (final name in list) {
      if (name is String) selected.add(name);
      if (name is Json) {
        for (final key in [
          'important_property',
          'status_effect_value',
          'property',
          'name',
        ]) {
          if (name[key] case final String value) selected.add(value);
        }
      }
    }
  }

  void readBlock(Json block) {
    final text = plain(block['loc_string']);
    if (text.isNotEmpty && text != desc && text.length > 3) details.add(text);
    for (final key in [
      'properties',
      'elevated_properties',
      'important_properties',
      'basic_properties',
    ]) {
      register(block[key]);
    }
  }

  for (final section in rows(item['tooltip_sections'] ?? [])) {
    for (final block in rows(section['section_attributes'] ?? [])) {
      readBlock(block);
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
  for (final MapEntry(:key, :value) in properties.entries) {
    final prop = fields(value);
    if (prop['tooltip_section'] != null ||
        prop['provided_property_type'] != null ||
        (prop['label'] != null && !important.contains(key))) {
      selected.add(key);
    }
  }

  final values = <Json>[];
  for (final key in {...important, ...selected}) {
    if (!properties.containsKey(key)) continue;
    final property = fields(properties[key]);
    final raw = property['value'];
    final number = _numeric(raw);
    if (raw == null ||
        raw == '' ||
        number == 0 ||
        property['disable_value'] == true) {
      continue;
    }
    if (!selected.contains(key)) {
      if (key == 'AbilityCharges' && number == 1) continue;
      if (!ability &&
          item['is_active_item'] != true &&
          key != 'AbilityCooldown') {
        continue;
      }
      if (!ability && key == 'AbilityCastDelay') continue;
    }
    final label = _label(property, key);
    if (label.isEmpty) continue;
    final unit = _unit(property, key);
    final note = <String>[];
    if (property['street_brawl_value'] case final brawl?) {
      note.add('乱斗 ${_format(brawl, unit)}');
    }
    final scaling = fields(property['scale_function']);
    if (scaling['stat_scale'] case final num scale when scale != 0) {
      final factor = switch (scaling['specific_stat_scale_type']) {
        'ETechPower' => '元灵力量',
        'EWeaponPower' => '武器伤害',
        'EMaxHealth' => '最大生命',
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
    values.add({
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
      final label = _label(prop, key);
      final unit = _unit(prop, key);
      final formatted = _format(delta, unit, sign: true);
      if (label.isEmpty || formatted.isEmpty) continue;
      if (!skill && base != null && bonus != null) {
        result.add({
          'label': label,
          'value': '${_format(base, unit)} → ${_format(base + bonus, unit)}',
          'detail': '变化 $formatted',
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
      final tier = plain(description['t${n + 1}_desc']);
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
  return {
    'description': {'desc': desc},
    if (values.isNotEmpty) 'stats': values,
    if (details.isNotEmpty) 'effects': details.toList(),
    if (enhanced.isNotEmpty) 'enhanced': enhanced,
    if (corrupted.isNotEmpty) 'corrupted': corrupted,
    if (levels.any((list) => list.isNotEmpty)) 'levels': levels,
  };
}

String _label(Json property, String key) {
  final raw = plain(property['label']);
  if (raw.isNotEmpty && !raw.startsWith('#')) return raw;
  final alt = plain(property['postvalue_label']);
  if (alt.isNotEmpty && !alt.startsWith('#')) return alt;
  return winterPropertyNames[key] ??
      _common[key] ??
      key.replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}');
}

const _common = {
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

String _unit(Json property, String key) {
  final unit = plain(property['postfix']);
  if (unit.isNotEmpty) return unit;
  if (key.endsWith('Percent') || key.endsWith('Pct')) return '%';
  if (property['value'].toString().endsWith('m')) return '米';
  if (key.endsWith('Duration') ||
      key.endsWith('Cooldown') ||
      key.endsWith('Delay') ||
      key.endsWith('Time') ||
      key.endsWith('Window') ||
      key.endsWith('Lifetime')) {
    return '秒';
  }
  return '';
}

final _scalar = RegExp(r'^([+-]?\d+(?:\.\d+)?)(?:m|s|%)?$');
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
