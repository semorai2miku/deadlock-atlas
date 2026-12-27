import 'dart:convert';

import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/deadlock/build_batch.dart';
import 'package:luma/src/deadlock/catalog_codec.dart';
import 'package:luma/src/deadlock/json_fields.dart';
import 'package:luma/src/deadlock/leaderboard_codec.dart';
import 'package:luma/src/deadlock/replay_codec.dart';
import 'package:luma/src/deadlock/report_codec.dart';
import 'package:luma/src/deadlock/statistics_codec.dart';
import 'package:luma/src/deadlock/updates_codec.dart';
import 'package:luma/src/l10n/language.dart';

export 'package:luma/src/deadlock/catalog_codec.dart'
    show heroesFrom, itemsFrom, englishHeroesFrom, englishItemsFrom, picture;
export 'package:luma/src/deadlock/json_fields.dart' show plain;
export 'package:luma/src/deadlock/report_codec.dart' show kindFrom, reportsFrom;

MatchHistory historyFrom(Object? data, int account) {
  final list = rows(data);
  return MatchHistory(
    list.map((row) {
      if (row['account_id'] != account) throw const FormatException('玩家不匹配');
      return PlayedGame(
        id: positive(row['match_id']),
        time: matchTime(row['start_time']),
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

Map<int, PlayerRank> participantRanksFrom(Object? data) => {
  for (final row in rows(data))
    if (number(row['account_id']) case final int id when PlayerId.valid(id))
      id: ?PlayerRank.fromBadge(number(row['badge'])),
};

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
  for (final row in rows(data)) positive(row['match_id']): combatStats(row),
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
        ...pick(stats, combatFields),
      });
    }
  }
  return output;
}

// These are literal names, including mixed languages, punctuation and game
// tokens. Never send them through the HTML cleaner or the UI translations.
String _guideName(Object? name) => name is String
    ? name.replaceAll(RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]'), '')
    : '';

CommunityPage guidesFrom(Object? data, int? selectedHero) {
  final builds = rows(data);
  final guides = <Guide>[];
  for (final row in builds.take(CommunityPage.size)) {
    final build = fields(row['hero_build']);
    final hero = positive(build['hero_id']);
    if (selectedHero != null && selectedHero != hero) {
      throw const FormatException('出装英雄不匹配');
    }
    final author = number(build['author_account_id']);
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
            _guideName(section['name']),
            ids,
            plain(section['description']),
            optional: section['optional'] == true,
          ),
        );
      }
    }
    if (sections.isEmpty || build['development_build'] == true) continue;
    final abilityOrder = fields(fields(build['details'])['ability_order']);
    final unlocks = <int>{};
    final stages = <(int, int)>{};
    final steps = <GuideStep>[];
    // 同一个方案可能同时包含旧的顺序和交错顺序。同一技能的同一档只计一次。
    for (final change in rows(abilityOrder['currency_changes'] ?? [])) {
      final ability = number(change['ability_id']);
      final delta = number(change['delta']);
      if (ability == null || delta == null || delta >= 0) continue;
      if (change['currency_type'] == 2 && unlocks.add(ability)) {
        steps.add((skill: ability, cost: 0));
      }
      if (change['currency_type'] == 1 && stages.add((ability, delta))) {
        steps.add((skill: ability, cost: -delta));
      }
    }
    guides.add(
      Guide(
        id: positive(build['hero_build_id']),
        hero: hero,
        author: PlayerId.valid(author) ? author : null,
        title: _guideName(build['name']),
        note: plain(build['description']),
        updated: instant(build['last_updated_timestamp']),
        favorites: number(row['num_favorites']) ?? 0,
        sections: sections,
        unlocks: unlocks.toList(),
        levels: [for (final step in stages) step.$1],
        steps: steps,
      ),
    );
  }
  return CommunityPage(guides, hasNext: builds.length > CommunityPage.size);
}

/// 只保留本功能要用的字段。Steam 好友、真名等从不落库。
String compactResponse(
  String body,
  String path,
  String? accountIds, {
  AppLanguage language = AppLanguage.zh,
  String? graphQuery,
}) {
  final json = jsonDecode(body);
  if (path == '/events/ajaxgetpartnereventspageable/') {
    return jsonEncode(compactSteamNews(json));
  }
  if (path == '/v2/patches') return jsonEncode(compactUpdates(json));
  if (path == '/v1/assets/ranked-seasons') {
    return jsonEncode(compactSeasons(json));
  }
  if (path == '/v1/analytics/scoreboards/players') {
    return jsonEncode(compactLadder(json));
  }
  if (path == '/v1/players/hero-stats' || path == '/v1/players/region') {
    return jsonEncode(
      compactLadderDetails(json, accountIds, regions: path.endsWith('/region')),
    );
  }
  if (path.startsWith('/v1/analytics/')) {
    return jsonEncode(compactSamples(json, path));
  }
  if (path.endsWith('match-history')) {
    final account = int.parse(path.split('/')[3]);
    for (final row in rows(json)) {
      if (row['account_id'] != account) throw const FormatException('账号不匹配');
      positive(row['match_id']);
      matchTime(row['start_time']);
    }
    return body;
  }
  if (path == '/v1/players/rank') {
    final ids = accountIds?.split(',').toSet() ?? const <String>{};
    return jsonEncode([
      for (final row in rows(json))
        if (ids.contains(row['account_id'].toString()))
          pick(row, const ['account_id', 'badge']),
    ]);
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
  final replay = RegExp(r'^/v1/matches/([0-9]+)/metadata$').firstMatch(path);
  if (replay != null) {
    return jsonEncode(compactReplay(json, positive(int.tryParse(replay[1]!))));
  }
  if (path.endsWith('/metadata') && accountIds != null) {
    return jsonEncode(_combatRows(json, positive(int.tryParse(accountIds))));
  }
  if (path.endsWith('/metadata')) {
    final reduced = compactReports(json);
    reportsFrom(reduced);
    return jsonEncode(reduced);
  }
  if (path == '/v1/graphql') {
    final reduced = [
      for (final row in publishedBuildRows(json, graphQuery))
        _compactBuild(row),
    ];
    guidesFrom(reduced, null);
    return jsonEncode(reduced);
  }
  if (path.endsWith('/builds')) {
    return jsonEncode([for (final row in rows(json)) _compactBuild(row)]);
  }
  if (path.endsWith('/heroes')) {
    final reduced = compactHeroes(json);
    heroesFrom(reduced, language: language);
    return jsonEncode(reduced);
  }
  if (path.endsWith('/items')) {
    final reduced = compactItems(json, language: language);
    itemsFrom(reduced, language: language);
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
    'num_favorites': row['num_favorites'],
    'hero_build': {
      ...pick(guide, [
        'hero_build_id',
        'author_account_id',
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
              ...pick(section, ['name', 'description', 'optional']),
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
