import 'dart:convert';

import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/matches.dart';

typedef Json = Map<String, dynamic>;

List<Json> rows(Object? value) {
  if (value is! List) throw const FormatException('需要列表');
  return value.map((item) {
    if (item is! Json) throw const FormatException('列表项格式不符');
    return item;
  }).toList();
}

Json fields(Object? value) => value is Json ? value : const {};
int? number(Object? value) => value is int ? value : null;
int positive(Object? value) {
  if (value is int && value > 0) return value;
  throw const FormatException('编号无效');
}

String plain(Object? value) {
  if (value is! String) return '';
  return value
      .replaceAll(
        RegExp(r'<svg\b[^>]*>.*?</svg>', dotAll: true, caseSensitive: false),
        '',
      )
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll(RegExp(r'[\x00-\x09\x0b-\x1f\u202a-\u202e\u2066-\u2069]'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .trim();
}

DateTime? instant(Object? value) {
  if (value is int && value > 0 && value < 10000000000) {
    return DateTime.fromMillisecondsSinceEpoch(value * 1000, isUtc: true);
  }
  if (value is String) {
    final result = DateTime.tryParse(value);
    if (result != null && result.isUtc) return result;
    return DateTime.tryParse('${value}Z');
  }
  return null;
}

DateTime _time(Object? value) =>
    instant(value) ?? (throw const FormatException('对局时间无效'));
int? _team(Object? value) => switch (value) {
  'Team0' || 0 => 0,
  'Team1' || 1 => 1,
  _ => null,
};

String mode(Object? match, Object? game) {
  if (game == 4 || game == 'StreetBrawl' || game == 'Street_Brawl') {
    return '街头乱斗';
  }
  return switch (match) {
    'Ranked' || 4 => '排位',
    'Unranked' || 1 => '普通',
    'PrivateLobby' => '私人大厅',
    'CoopBot' => '人机',
    _ => '对局',
  };
}

MatchHistory historyFrom(Object? data, int account) {
  final list = rows(data);
  return MatchHistory(
    list.map((row) {
      if (row['account_id'] != account) throw const FormatException('玩家不匹配');
      return PlayedGame(
        id: positive(row['match_id']),
        time: _time(row['start_time']),
        hero: number(row['hero_id']) ?? 0,
        seconds: number(row['match_duration_s']),
        outcome: Outcome.fromCode(number(row['player_match_outcome'])),
        mode: mode(row['match_mode'], row['game_mode']),
        performance: Performance(
          kills: number(row['player_kills']),
          deaths: number(row['player_deaths']),
          assists: number(row['player_assists']),
          souls: number(row['net_worth']),
        ),
      );
    }),
  );
}

PlayerRank rankFrom(Object? value) {
  final row = fields(value);
  final tier = number(row['rank']);
  if (tier == null) throw const FormatException('缺少段位');
  return PlayerRank(
    tier,
    number(row['subrank']) ?? 0,
    instant(fields(row['last_match'])['start_time']),
  );
}

Participant _participant(Json player) {
  final finalStats = fields(player['final_stats']);
  final account = number(player['account_id']);
  return Participant(
    account: PlayerId.valid(account) ? account : null,
    hero: number(player['hero_id']) ?? 0,
    team: _team(player['team']) ?? -1,
    performance: Performance(
      kills: number(player['kills']),
      deaths: number(player['deaths']),
      assists: number(player['assists']),
      souls: number(player['net_worth']),
    ),
    damage: number(finalStats['player_damage']),
    taken: number(finalStats['player_damage_taken']),
    healing: number(finalStats['player_healing']),
  );
}

List<MatchReport> reportsFrom(Object? data) => [
  for (final m in rows(data))
    MatchReport(
      id: positive(m['match_id']),
      time: _time(m['start_time']),
      seconds: number(m['duration_s']),
      mode: mode(m['match_mode'], m['game_mode']),
      winner: m['not_scored'] == true ? null : _team(m['winning_team']),
      players: rows(m['players'] ?? [])
          .map(_participant)
          .toList(growable: false),
    ),
];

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

Map<int, HeroEntry> heroesFrom(Object? data) {
  final heroes = <int, HeroEntry>{};
  for (final row in rows(data)) {
    final id = positive(row['id']);
    final images = fields(row['images']);
    final description = fields(row['description']);
    final items = fields(row['items']);
    heroes[id] = HeroEntry(
      id: id,
      name: plain(row['name']),
      alias: plain(row['search_name']),
      icon: picture(images['icon_image_small_webp']),
      card: picture(images['icon_hero_card_webp']),
      role: plain(description['role']),
      description: plain(description['playstyle']),
      skills: [
        for (var j = 1; j <= 4; j++)
          if (items['signature$j'] case final String name) name,
      ],
    );
  }
  if (heroes.isEmpty) throw const FormatException('英雄列表为空');
  return heroes;
}

ItemCatalog itemsFrom(Object? data) {
  final result = <ItemEntry>[];
  for (final row in rows(data)) {
    final name = plain(row['name']);
    if (name.isEmpty || number(row['id']) == null) continue;
    result.add(
      ItemEntry(
        id: row['id'] as int,
        key: plain(row['class_name']),
        name: name,
        image: picture(row['shop_image_webp'] ?? row['image_webp']),
        description: plain(fields(row['description'])['desc']),
        category: switch (row['item_slot_type']) {
          'weapon' => '武器',
          'vitality' => '活力',
          'spirit' => '元灵',
          _ => row['type'] == 'ability' ? '技能' : '装备',
        },
        cost: number(row['cost']),
        inShop: row['type'] == 'upgrade' && row['shopable'] == true,
      ),
    );
  }
  if (result.isEmpty) throw const FormatException('装备列表为空');
  return ItemCatalog(result);
}

List<Guide> guidesFrom(Object? data, int hero) {
  final guides = <Guide>[];
  for (final row in rows(data)) {
    final build = fields(row['hero_build']);
    if (build['hero_id'] != hero) throw const FormatException('出装英雄不匹配');
    final sections = <GuideSection>[];
    for (final section in rows(
      fields(build['details'])['mod_categories'] ?? [],
    )) {
      final ids = [
        for (final m in rows(section['mods'] ?? []))
          if (number(m['ability_id']) case final int id) id,
      ];
      if (ids.isNotEmpty) {
        sections.add(
          GuideSection(
            plain(section['name']),
            ids,
            plain(section['description']),
          ),
        );
      }
    }
    if (sections.isEmpty) continue;
    guides.add(
      Guide(
        id: positive(build['hero_build_id']),
        hero: hero,
        title: plain(build['name']),
        note: plain(build['description']),
        updated: instant(build['last_updated_timestamp']),
        favorites: number(row['num_weekly_favorites']) ?? 0,
        sections: sections,
      ),
    );
  }
  return guides;
}

/// 只保留本功能要用的字段。Steam 好友、真名等从不落库。
String compactResponse(String body, String path, String? accountIds) {
  final json = jsonDecode(body);
  if (path.endsWith('match-history')) {
    final account = int.parse(path.split('/')[3]);
    for (final row in rows(json)) {
      if (row['account_id'] != account) throw const FormatException('账号不匹配');
      positive(row['match_id']);
      _time(row['start_time']);
    }
    return body;
  }
  if (path.endsWith('/rank')) {
    rankFrom(json);
    return body;
  }
  if (path.endsWith('/steam')) {
    return jsonEncode({
      for (final row in rows(json))
        if (row['account_id'].toString() == accountIds)
          'name': plain(row['personaname']),
    });
  }
  if (path.endsWith('/metadata')) {
    reportsFrom(json);
    return body;
  }
  if (path.endsWith('/heroes')) {
    heroesFrom(json);
    return jsonEncode([
      for (final row in rows(json))
        _pick(row, [
          'id',
          'name',
          'search_name',
          'items',
          'images',
          'description',
        ]),
    ]);
  }
  if (path.endsWith('/items')) {
    final reduced = [
      for (final row in rows(json))
        if (row['type'] == 'upgrade' || row['type'] == 'ability')
          {
            ..._pick(row, [
              'id',
              'name',
              'class_name',
              'type',
              'shopable',
              'cost',
              'shop_image_webp',
              'image_webp',
              'item_slot_type',
            ]),
            'description': {'desc': plain(fields(row['description'])['desc'])},
          },
    ];
    itemsFrom(reduced);
    return jsonEncode(reduced);
  }
  rows(json);
  return body;
}

Json _pick(Json row, List<String> keys) => {
  for (final k in keys)
    if (row.containsKey(k)) k: row[k],
};
