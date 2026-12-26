import 'dart:convert';

import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/matches.dart';

import 'package:luma/src/deadlock/json_fields.dart';
import 'package:luma/src/deadlock/statistics_codec.dart';
import 'package:luma/src/deadlock/updates_codec.dart';

export 'package:luma/src/deadlock/json_fields.dart' show plain;

DateTime _time(Object? value) =>
    instant(value) ?? (throw const FormatException('对局时间无效'));
int? _team(Object? value) => switch (value) {
  'Team0' || 0 => 0,
  'Team1' || 1 => 1,
  _ => null,
};

/// 乱斗和匹配可能具有同一 match_mode，必须先区分 game_mode。
MatchKind kindFrom(Object? match, Object? game) {
  if (game == 4 ||
      game == 'StreetBrawl' ||
      game == 'Street_Brawl' ||
      game == 'street_brawl') {
    return MatchKind.brawl;
  }
  if (game != null && game != 1 && game != 'Normal' && game != 'normal') {
    return MatchKind.other;
  }
  return switch (match) {
    4 || 'Ranked' || 'ranked' => MatchKind.ranked,
    1 || 'Unranked' || 'unranked' => MatchKind.casual,
    2 || 'PrivateLobby' || 'private_lobby' => MatchKind.custom,
    3 || 'CoopBot' || 'coop_bot' => MatchKind.bots,
    _ => MatchKind.other,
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
        kind: kindFrom(row['match_mode'], row['game_mode']),
        badge: number(row['ranked_display_badge']),
        rankDelta: number(row['ranked_delta']),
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

RankDistribution distributionFrom(Object? data) {
  final counts = <int, int>{};
  for (final row in rows(data)) {
    final badge = number(row['badge']);
    final players = number(row['players']);
    if (badge != null &&
        PlayerRank.validBadge(badge) &&
        players != null &&
        players >= 0) {
      counts[badge] = players;
    }
  }
  return RankDistribution(counts);
}

String? publicAvatar(Object? url) {
  if (url is! String) return null;
  final uri = Uri.tryParse(url);
  return uri != null &&
          uri.scheme == 'https' &&
          uri.host == 'avatars.steamstatic.com' &&
          uri.userInfo.isEmpty &&
          !uri.hasPort &&
          !uri.hasFragment &&
          !uri.hasQuery &&
          RegExp(r'^/[a-fA-F0-9]{40}_medium\.jpg$').hasMatch(uri.path)
      ? url
      : null;
}

PublicProfile profileFrom(Object? data) {
  final profile = fields(data);
  return PublicProfile(
    plain(profile['name']),
    avatar: publicAvatar(profile['avatar']),
  );
}

Map<int, PublicProfile> profilesFrom(Object? data) => {
  for (final row in rows(data))
    if (PlayerId.valid(number(row['id'])))
      positive(row['id']): profileFrom(row),
};

List<Json> _publicProfiles(Object? value, {Set<String>? requested}) => [
  for (final row in rows(value))
    if (PlayerId.valid(number(row['account_id'])) &&
        (requested == null || requested.contains(row['account_id'].toString())))
      {
        'id': row['account_id'],
        'name': plain(row['personaname']),
        'avatar': ?publicAvatar(row['avatarmedium']),
      },
];

Map<int, CombatStats> combatFrom(Object? data) => {
  for (final row in rows(data))
    positive(row['match_id']): CombatStats(
      damage: number(row['player_damage']),
      objective: number(row['boss_damage']),
      hit: number(row['shots_hit']),
      missed: number(row['shots_missed']),
      heroHits: number(row['hero_bullets_hit']),
      criticalHits: number(row['hero_bullets_hit_crit']),
    ),
};

List<Json> _combatRows(Object? data, int account) {
  final output = <Json>[];
  for (final match in rows(data)) {
    for (final player in rows(match['players'] ?? [])) {
      if (player['account_id'] != account) continue;
      final stats = fields(player['final_stats']);
      if (stats.isEmpty) continue;
      output.add({
        'match_id': positive(match['match_id']),
        ...pick(stats, const [
          'player_damage',
          'boss_damage',
          'shots_hit',
          'shots_missed',
          'hero_bullets_hit',
          'hero_bullets_hit_crit',
        ]),
      });
    }
  }
  return output;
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
      mode: kindFrom(m['match_mode'], m['game_mode']).label,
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
    if (sections.isEmpty || build['development_build'] == true) continue;
    final abilityOrder = fields(fields(build['details'])['ability_order']);
    final unlocks = <int>{};
    final stages = <(int, int)>{};
    // 同一个方案可能同时包含旧的顺序和交错顺序。同一技能的同一档只计一次。
    for (final change in rows(abilityOrder['currency_changes'] ?? [])) {
      final ability = number(change['ability_id']);
      final delta = number(change['delta']);
      if (ability == null || delta == null || delta >= 0) continue;
      if (change['currency_type'] == 2) unlocks.add(ability);
      if (change['currency_type'] == 1) stages.add((ability, delta));
    }
    guides.add(
      Guide(
        id: positive(build['hero_build_id']),
        hero: hero,
        title: plain(build['name']),
        note: plain(build['description']),
        updated: instant(build['last_updated_timestamp']),
        favorites: number(row['num_weekly_favorites']) ?? 0,
        sections: sections,
        unlocks: unlocks.toList(),
        levels: [for (final step in stages) step.$1],
      ),
    );
  }
  return guides;
}

/// 只保留本功能要用的字段。Steam 好友、真名等从不落库。
String compactResponse(
  String body,
  String path,
  String? accountIds, {
  int? articleId,
}) {
  final json = jsonDecode(body);
  if (path == '/x/article/view') {
    return jsonEncode(compactArticle(json, articleId));
  }
  if (path == '/x/article/list/web/articles' || path == '/v2/patches') {
    return jsonEncode(compactUpdates(json, chinese: path.startsWith('/x/')));
  }
  if (path.startsWith('/v1/analytics/')) {
    return jsonEncode(compactSamples(json, path));
  }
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
  if (path.endsWith('/steam-search')) {
    return jsonEncode(_publicProfiles(json).take(12).toList());
  }
  if (path.endsWith('/steam')) {
    if (accountIds != null && accountIds.contains(',')) {
      return jsonEncode(
        _publicProfiles(json, requested: accountIds.split(',').toSet()),
      );
    }
    for (final row in rows(json)) {
      if (row['account_id'].toString() == accountIds) {
        return jsonEncode({
          'name': plain(row['personaname']),
          'avatar': ?publicAvatar(row['avatarmedium']),
        });
      }
    }
    return '{}';
  }
  if (path.endsWith('/metadata') && accountIds != null) {
    return jsonEncode(_combatRows(json, positive(int.tryParse(accountIds))));
  }
  if (path.endsWith('/metadata')) {
    reportsFrom(json);
    return body;
  }
  if (path.endsWith('/builds')) {
    return jsonEncode([for (final row in rows(json)) _compactBuild(row)]);
  }
  if (path.endsWith('/heroes')) {
    heroesFrom(json);
    return jsonEncode([
      for (final row in rows(json))
        pick(row, [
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
            ...pick(row, [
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

Json _compactBuild(Json row) {
  final guide = fields(row['hero_build']);
  final details = fields(guide['details']);
  final steps = fields(details['ability_order']);
  return {
    'num_weekly_favorites': row['num_weekly_favorites'],
    'hero_build': {
      ...pick(guide, [
        'hero_build_id',
        'hero_id',
        'name',
        'description',
        'last_updated_timestamp',
        'development_build',
      ]),
      'details': {
        'ability_order': {
          'currency_changes': [
            for (final step in rows(steps['currency_changes'] ?? []))
              pick(step, ['ability_id', 'currency_type', 'delta']),
          ],
        },
        'mod_categories': [
          for (final section in rows(details['mod_categories'] ?? []))
            {
              ...pick(section, ['name', 'description']),
              'mods': [
                for (final mod in rows(section['mods'] ?? []))
                  pick(mod, ['ability_id']),
              ],
            },
        ],
      },
    },
  };
}
