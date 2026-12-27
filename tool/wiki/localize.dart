import 'package:luma/src/deadlock/json_fields.dart';
import 'package:luma/src/deadlock/winter_items.dart';

const _weapons = {
  'RapidFire': '连射',
  'LongRange': '远距离',
  'MediumRange': '中距离',
  'CloseRange': '近距离',
  'Spreadshot': '霰射',
  'HeavyHitter': '重火力',
  'BeamWeapon': '射线',
  'BurstFire': '点射',
  'Projectile': '抛射',
  'Bouncy': '弹跳',
};
const _headers = {
  'AbilityCastDelay': '前摇',
  'AbilityCastRange': '施法距离',
  'AbilityCharges': '充能',
  'AbilityCooldown': '冷却',
  'AbilityCooldownBetweenCharge': '充能间隔',
  'AbilityDuration': '持续',
  'AbilityChannelTime': '引导',
  'WaveEndRadius': '冲击波半径',
  'PerTargetCooldown': '单目标冷却',
  'Radius': '半径',
  'ImpactRadius': '冲击半径',
};
const _targets = {
  'HeroEnemy': '敌方英雄',
  'HeroFriendly': '友方英雄',
  'MinionEnemy': '敌方召唤物',
  'BossEnemy': '敌方建筑',
  'TrooperEnemy': '敌方小兵',
  'Neutral': '中立单位',
  'AllEnemy': '敌方单位',
  'AllFriendly': '友方单位',
  'MinionFriendly': '友方召唤物',
  'TrooperFriendly': '友方小兵',
  'Hero': '双方英雄',
  'Trooper': '双方小兵',
  'CreepEnemy': '敌方非英雄单位',
};
String _digits(num value) =>
    value.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');

Json heroPage(Json hero, String summary, Json localized, String note) {
  final weapon = fields(hero['Weapon']);
  final id = hero['Id'];
  final name = plain(localized['name']);
  return {
    'summary': summary,
    'weapon': {
      'name': id == 79 && name == '武器伤害' ? '漫漫长夜（暂译）' : name,
      'note': note,
      'singleHit': weapon['HitOnceAcrossAllBullets'] == true,
      'canCrit': weapon['CanCrit'] != false && id != 76,
    },
    'tags': [
      for (final type
          in (weapon['WeaponTypes'] as List? ?? const []).whereType<String>())
        if (type.endsWith('_BurstFire') && (id == 63 || id == 79))
          '连射'
        else
          ?_weapons[type.split('_').last],
    ],
    'values': [
      if (weapon['SustainedDPS'] case final num dps when dps > 0)
        {'key': 'reloadDps', 'label': '含换弹秒伤', 'value': dps.toStringAsFixed(1)},
      if (weapon['ShootMoveSpeed'] case final num speed when speed > 0)
        {'label': '射击时移速', 'value': '${_digits(speed * 100)}%'},
      if (weapon['ReloadMovespeed'] case final num speed when speed > 0)
        {'label': '换弹时移速', 'value': '${_digits(speed * 100)}%'},
    ],
  };
}

String _label(String key, Json prop, Json localized) {
  if (key == 'TossDuration') return '击飞时长';
  if (key == 'Damage' && prop['Type'] == 'tech_damage') return '元灵伤害';
  if (key == 'MeleeDamage') return '近战伤害';
  if (key == 'HeavyMeleeDamage') return '重击伤害';
  for (final text in [
    _headers[key],
    localized['label'],
    localized['postvalue_label'],
    winterPropertyNames[key],
  ]) {
    if (text is String && RegExp(r'[\u3400-\u9fff]').hasMatch(text)) {
      return plain(text);
    }
  }
  return '';
}

Json? _metric(String key, Json prop, Json local, Json hero) {
  final label = _label(key, prop, local);
  if (label.isEmpty) return null;
  final raw = prop['Value'];
  final type = plain(prop['Type']);
  final scale = fields(prop['Scale']);
  final coeff = scale['Value'];
  final source = scale['Type'];
  final factor = switch (source) {
    'melee' => '轻近战',
    'heavy_melee' => '重近战',
    'spirit' => '元灵力量',
    'weapon' => '武器伤害',
    'health' => '最大生命',
    _ => '',
  };
  final melee = source == 'melee' || source == 'heavy_melee';
  final numberText = raw.toString().replaceFirst(RegExp(r'(m|s|%)$'), '');
  final base = num.tryParse(numberText);
  if (base == null || !base.isFinite) return null;
  var value = base;
  if (melee && coeff is num) {
    final attack =
        hero[source == 'melee' ? 'LightMeleeDamage' : 'HeavyMeleeDamage'];
    if (attack is num) value += attack * coeff;
  }
  if (value == 0 || value == -1 && key.startsWith('Ability')) return null;
  final suffix = plain(local['postfix']);
  final unit = switch (key) {
    'AbilityCharges' => '次',
    'AbilityCastDelay' ||
    'AbilityDuration' ||
    'AbilityChannelTime' ||
    'AbilityCooldownBetweenCharge' ||
    'AbilityCooldown' ||
    'PerTargetCooldown' => '秒',
    'AbilityCastRange' => '米',
    _ when suffix.isNotEmpty && !suffix.startsWith('#') => suffix,
    _ when raw.toString().endsWith('m') => '米',
    _ when raw.toString().endsWith('%') => '%',
    _ when type == 'duration' || type == 'time' => '秒',
    _
        when (type == 'radius' || type == 'distance') &&
            !const {'TargetsPerTick', 'MaxStacks'}.contains(key) =>
      '米',
    _ => '',
  };
  return {
    'key': key,
    if (melee) 'computed': true,
    'label': label,
    'value': '${_digits(value)}$unit',
    if (factor.isNotEmpty && coeff is num && coeff != 0)
      'detail': '$factor × ${_digits(coeff)}',
    'tone': switch (type) {
      'melee_damage' || 'bullet_damage' || 'fire_rate' => 'weapon',
      'tech_damage' || 'spirit' => 'spirit',
      'healing' || 'health' || 'combat_barrier' => 'vitality',
      _ => 'neutral',
    },
  };
}

Json abilityPage(Json card, Json localized, Json hero, String note) {
  final properties = fields(localized['properties']);
  final headers = <Json>[], values = <Json>[];
  final hidden = <String>[];
  final seen = <String>{};
  void add(String key, Json prop, List<Json> group) {
    final row = _metric(key, prop, fields(properties[key]), hero);
    if (row != null && seen.add(key)) group.add(row);
  }

  for (final row in fields(card['Headers']).entries) {
    final data = fields(row.value);
    if (data['Hidden'] == true) {
      hidden.add(row.key);
    } else {
      add(row.key, data, headers);
    }
  }
  for (final section in card.entries.where((e) => e.key.startsWith('Info'))) {
    final main = fields(fields(section.value)['Main']);
    for (final prop in (main['Props'] as List? ?? const []).whereType<Json>()) {
      add(plain(prop['Key']), prop, values);
    }
  }
  return {
    'headers': headers,
    'values': values,
    if (hidden.isNotEmpty) 'hidden': hidden,
    'notes': note.split('/'),
  };
}

Json itemPage(Json card, Json item, String? note) {
  final seen = <String>{};
  final properties = fields(item['properties']);
  final values = <Json>[];
  for (final section in card.entries.where((e) => e.key.startsWith('Info'))) {
    for (final name in ['Main', 'Alt']) {
      final list = fields(section.value)[name];
      if (list is! List) continue;
      for (final prop in list.whereType<Json>()) {
        final key = plain(prop['Key']);
        if (key.isEmpty || !seen.add(key)) continue;
        final row = _metric(key, prop, fields(properties[key]), const {});
        if (row != null) values.add(row);
      }
    }
  }
  return {
    if (note != null) 'notes': note.split('/'),
    'traits': [
      if (card['IsImbue'] == true) '技能灌注',
      if (card['Activation'] == 'InstantCastToggle') '可开关',
      if (card['StreetBrawl'] == true) '街头乱斗',
    ],
    'tags': [
      for (final target
          in (card['TargetTypes'] as List? ?? const []).whereType<String>())
        // 跳弹射击的卡片列出了建筑，但条目注明建筑不能作为弹射起点。
        if (card['Key'] != 'upgrade_ricochet' || target != 'BossEnemy')
          ?_targets[target],
    ],
    'values': values,
  };
}
