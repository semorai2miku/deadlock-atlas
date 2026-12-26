import 'dart:convert';

import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/updates.dart';

class MemoryJournal implements JournalStore {
  final records = <Uri, GameUpdate>{};
  @override
  Future<List<GameUpdate>> read() async => records.values.toList();
  @override
  Future<void> save(List<GameUpdate> rows) async {
    for (final entry in rows) {
      final text = records[entry.link]?.articleText;
      records[entry.link] = !entry.complete && text != null
          ? entry.withArticle(text)
          : entry;
    }
  }
}

class MemoryDocuments implements DocumentStore {
  final values = <String, CachedDocument>{};
  @override
  Future<void> clear() async => values.clear();
  @override
  Future<CachedDocument?> read(String key) async => values[key];
  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }

  @override
  Stream<CachedDocument?> watch(String key) => Stream.value(values[key]);
  @override
  Future<void> write(String key, CachedDocument document) async {
    values[key] = document;
  }
}

class MemoryPreferences implements PreferenceStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }
}

class SampleFeeds implements DocumentClient {
  final requests = <Uri>[];
  Iterable<String> get paths => requests.map((uri) => uri.path);
  Iterable<Uri> get battleDetails => requests.where(
    (uri) =>
        uri.path.endsWith('/metadata') &&
        uri.queryParameters.containsKey('account_ids'),
  );
  bool offline = false;
  int games = 25;
  static const names = [
    '炽焱',
    '柒',
    '薇妲',
    '盖斯特夫人',
    '亚伯兰',
    '灵魅',
    '麦金妮',
    '悖论',
    '奇能',
    '开尔文',
    '岚梦',
    '哈雷黛',
  ];
  static const ids = [1, 2, 3, 4, 6, 7, 8, 10, 11, 12, 13, 14];
  Object sample(Uri uri) {
    final id = int.tryParse(uri.pathSegments.elementAtOrNull(2) ?? '') ?? 1;
    final auto = uri.queryParameters['match_ids'];
    switch (uri.pathSegments.last) {
      case 'articles':
        return {
          'code': 0,
          'data': {
            'articles': [
              for (var i = 0; i < 9; i++)
                {
                  'id': 80001 + i,
                  'title': [
                    '地图与野怪调整',
                    '街头乱斗平衡性更新',
                    '版本修复日志',
                    '道具与装备调整',
                    '英雄改动说明',
                    '赛季与匹配更新',
                    '街头乱斗热修复',
                    '冬日活动开放',
                    '节日商店与平衡性调整',
                  ][i],
                  'publish_time': 1798190000 - (8 - i) * 286800,
                  'summary': '本次更新涵盖英雄、物品和地图。',
                },
            ],
          },
        };
      case 'view':
        final stamp = uri.queryParameters['id'] == '80009'
            ? '<p>更新时间：2026年12月23日 23:00（北京时间）</p>'
            : '';
        return {
          'code': 0,
          'data': {
            'id': int.parse(uri.queryParameters['id']!),
            'list': {'id': 881299},
            'content':
                '$stamp<p>预览内容 · 以下为示例排版</p><p>节日活动</p><p>活动期间，玩家可以在经纪商处选择限定物品。物品详情可在图鉴的「圣诞特供」中查看。</p>'
                '<p>英雄调整</p><ul><li>炽焱：技能的基础冷却时间从 18 秒调整至 16 秒。</li><li>柒：技能射程从 12 米增加至 14 米。</li><li>优化了技能命中时的视觉反馈。</li></ul>'
                '<p>物品与界面</p><p>修复了物品提示中缺失合成信息的问题。</p>',
          },
        };
      case 'patches':
        return [
          {
            'source': 'steam',
            'title': 'Game Update',
            'pub_date': '2026-12-23T15:00:00Z',
            'link':
                'https://store.steampowered.com/news/app/1422450/view/123456',
            'content': '<p>Sample patch</p>',
          },
          {
            'source': 'steam',
            'title': 'Previous update',
            'pub_date': '2026-12-19T03:35:22Z',
            'link':
                'https://store.steampowered.com/news/app/1422450/view/123453',
            'content': '<p>Previous version</p>',
          },
        ];
      case 'heroes':
        return [
          for (var i = 0; i < 12; i++)
            {
              'id': ids[i],
              'name': names[i],
              'search_name': i == 0 ? 'chiyan' : '',
              'description': {'role': '测试英雄', 'playstyle': '这是测试用的英雄介绍。'},
              'items': {
                'weapon_primary': 'sample_weapon',
                'signature1': 'fire',
              },
              'complexity': 1,
              'starting_stats': {
                'max_health': {'value': 785},
                'stamina': {'value': 3},
              },
              'standard_level_up_upgrades': {
                'MODIFIER_VALUE_BASE_HEALTH_FROM_LEVEL': 41,
              },
            },
        ];
      case 'match-history':
        return [
          for (var i = 0; i < games; i++)
            {
              'account_id': id,
              'match_id': 100000 + i,
              'hero_id': ids[i % 12],
              'start_time': 1798170000 + i * 3100,
              'match_mode': i % 5 == 1 || i % 5 == 3 ? 1 : 4,
              'game_mode': i % 5 == 3 ? 4 : 1,
              if (i % 5 != 1 && i % 5 != 3) ...{
                'ranked_delta': i % 5 < 3 ? 350 : -280,
                'ranked_display_badge': [
                  84,
                  85,
                  86,
                  91,
                  91,
                  92,
                  91,
                  92,
                ][(i ~/ 3).clamp(0, 7)],
              },
              'match_duration_s': 1310 + i * 16,
              'player_match_outcome': i % 5 < 3 ? 1 : 2,
              'player_kills': (i * 3) % 14,
              'player_deaths': i % 7,
              'player_assists': i % 11 + 4,
              'net_worth': 24000 + i * 930,
            },
        ];
      case 'steam-search':
        return [
          for (final user in [42, 77])
            {
              'account_id': user,
              'personaname': '同名玩家',
              'realname': 'hidden',
              'friends': [1],
            },
        ];
      case 'steam':
        final accounts = uri.queryParameters['account_ids']!.split(',');
        return [
          for (final account in accounts)
            {
              'account_id': int.parse(account),
              'personaname': accounts.length > 1 ? '参赛者$account' : '测试玩家',
            },
        ];
      case 'rank':
        return {
          'rank': 9,
          'subrank': 2,
          'last_match': {'start_time': 1798170000},
        };
      case 'distribution':
        return [
          {'badge': 91, 'players': 960},
          {'badge': 92, 'players': 26},
          {'badge': 93, 'players': 14},
        ];
      case 'metadata':
        // 第一行同一场天梯在战绩、结算和最后一个采样点使用相同示例数字。
        const kills = [2, 6, 7, 4, 5, 3, 3, 6, 5, 7, 4, 5];
        int souls(int p) =>
            p == 0 ? 46320 : 27300 + (p % 6) * 940 + (p ~/ 6) * 4100;
        int damage(int p) => p == 0 ? 15160 : 22300 + (p * 5) % 11 * 1450;
        const ticks = [180, 360, 540, 720, 900, 1200, 1500, 1694];
        if (uri.queryParameters['only_filtered_players'] == 'true') {
          return [
            for (final id in auto!.split(',').map(int.parse))
              {
                'match_id': id,
                'players': [
                  {
                    'account_id': int.parse(
                      uri.queryParameters['account_ids']!,
                    ),
                    'final_stats': {
                      'player_damage': 8600 + (id % 13) * 3280,
                      'boss_damage': 1650 + (id % 8) * 948,
                      'shots_hit': 570 + (id % 10) * 42,
                      'shots_missed': 568 + (id % 4) * 58,
                      'hero_bullets_hit': 238,
                      'hero_bullets_hit_crit': 13 + (id % 7) * 5,
                    },
                  },
                ],
              },
          ];
        }
        return [
          for (var m = 0; m < (auto == null ? 3 : 1); m++)
            {
              'match_id': auto == null ? 100024 - m : int.parse(auto),
              'winning_team': 'Team1',
              'duration_s': 1694 + m * 117,
              'match_mode': 'Ranked',
              'game_mode': 'Normal',
              'start_time': 1798244400 - 3300 * m,
              if (auto != null) ...{
                'objectives': [
                  {
                    'destroyed_time_s': 325,
                    'team': 'Team1',
                    'team_objective': 'Tier1Lane1',
                  },
                  {
                    'destroyed_time_s': 488,
                    'team': 'Team0',
                    'team_objective': 'Tier1Lane3',
                  },
                  {
                    'destroyed_time_s': 1002,
                    'team': 'Team1',
                    'team_objective': 'Tier2Lane4',
                  },
                  {
                    'destroyed_time_s': 1693,
                    'team': 'Team0',
                    'team_objective': 'Core',
                  },
                ],
                'mid_boss': [
                  {
                    'destroyed_time_s': 1081,
                    'team_killed': 'Team0',
                    'team_claimed': 'Team1',
                  },
                ],
              },
              'players': [
                for (var p = 0; p < 12; p++)
                  {
                    'team': 'Team${p ~/ 6}',
                    'hero_id': ids[(p + m * 3) % 12],
                    'account_id': 42 + p,
                    'kills': kills[p],
                    'deaths': kills[(p + 6) % 12],
                    'assists': p + 6,
                    'net_worth': souls(p),
                    'player_slot': p,
                    'player_level': 25 - p % 4,
                    'last_hits': 80 + p % 5 * 18,
                    'denies': 15 - p % 7,
                    if (auto != null) ...{
                      'stats_time_stamp_s': ticks,
                      'stats_net_worth': [
                        for (final fraction
                            in p < 6
                                ? [9, 19, 31, 42, 48, 64, 89, 100]
                                : [8, 16, 24, 32, 48, 67, 86, 100])
                          souls(p) * fraction ~/ 100,
                      ],
                      'stats_player_damage': [
                        for (final time in ticks) damage(p) * time ~/ 1694,
                      ],
                      'items': [
                        {'item_id': 1, 'game_time_s': 0, 'upgrade_id': 0},
                        {'item_id': 2, 'game_time_s': 94, 'sold_time_s': 536},
                        {'item_id': 1, 'game_time_s': 187, 'upgrade_id': 9865},
                        {'item_id': 3, 'game_time_s': 536, 'sold_time_s': 0},
                      ],
                      'death_details': [
                        for (var i = 0; i < kills[(p + 6) % 12]; i++)
                          {
                            'game_time_s': 98 + p * 32 + i * 196,
                            'killer_player_slot': (p + 6) % 12,
                            'death_duration_s': 9 + p + i * 6,
                          },
                      ],
                    },
                    'final_stats': {
                      'player_damage': damage(p),
                      'player_damage_taken': 16722 + p % 4 * 2190,
                      'boss_damage': p == 0 ? 1650 : 2356 + (p * 7) % 11 * 509,
                      'player_healing': 802 + (p * 3) % 7 * 823,
                      'teammate_healing': 477,
                      'player_barriering': 594,
                      'damage_mitigated': 4528,
                      'bullet_kills': kills[p] - 2,
                      'ability_kills': 1,
                      'melee_kills': 1,
                      'shots_hit': p == 0 ? 738 : 536 + p % 5 * 102,
                      'shots_missed': p == 0 ? 568 : 608 + p * 31,
                      'hero_bullets_hit': p == 0 ? 238 : 257,
                      'hero_bullets_hit_crit': p == 0 ? 18 : 6 + p % 8 * 5,
                    },
                  },
              ],
            },
        ];
      case 'items':
        return [
          {
            'type': 'weapon',
            'class_name': 'sample_weapon',
            'weapon_info': {
              'bullet_damage': 5.72,
              'cycle_time': 0.105,
              'bullets': 1,
              'clip_size': 27,
              'reload_duration': 2.25,
            },
          },
          {
            'type': 'upgrade',
            'id': 6,
            'class_name': 'upgrade_hand_warmers',
            'name': 'upgrade_hand_warmers',
            'shopable': true,
            'item_tier': 1,
            'properties': {
              'WarmedUpFireRate': {'value': 25},
            },
            'tooltip_sections': [
              {
                'section_attributes': [
                  {
                    'properties': ['WarmedUpFireRate'],
                  },
                ],
              },
            ],
          },
          {
            'type': 'upgrade',
            'id': 7,
            'class_name': 'legend',
            'name': '传说样品',
            'shopable': true,
            'item_tier': 5,
            'cost': 9999,
          },
          {
            'type': 'upgrade',
            'id': 8,
            'class_name': 'old',
            'name': '旧版装备',
            'shopable': true,
            'disabled': true,
          },
          for (var i = 1; i < 4; i++)
            {
              'type': i == 1 ? 'ability' : 'upgrade',
              'name': ['', '燃烧弹', '扩容弹匣', '快手连发'][i],
              'shopable': i > 1,
              'cost': 800,
              'id': i,
              'item_slot_type': 'weapon',
              'class_name': i == 1 ? 'fire' : 'mod$i',
              'description': {'desc': '物品描述'},
              'item_tier': 1,
              if (i == 3) 'component_items': ['mod2'],
              if (i == 2) ...{
                'properties': {
                  'Ammo': {'value': '30', 'postfix': '%', 'label': '最大弹药量'},
                },
                'upgrades': [
                  {
                    'property_upgrades': [
                      {'name': 'Ammo', 'bonus': '30'},
                    ],
                  },
                ],
                'corrupted_info': {
                  'property_upgrades': [
                    {'name': 'Ammo', 'bonus': '70'},
                  ],
                },
              },
            },
        ];
      case 'hero-stats':
        return [
          for (var i = 0; i < ids.length; i++)
            {
              'hero_id': ids[i],
              'matches': 10000 + i * 100,
              'wins': 5322 + (i * 257) % 480 - i * 24,
              'losses': 4678 - (i * 257) % 480 + i * 124,
              'total_kills': 76438 + i * 1281,
              'total_deaths': 49202 + i * 1700,
              'total_assists': 104288 + i * 821,
              'total_player_damage': 346718322 - i * 7432031,
              'total_net_worth': 428135211 + i * 1410989,
            },
        ];
      case 'item-stats':
        return [
          {
            'item_id': 2,
            'matches': 4800,
            'wins': 2580,
            'losses': 2220,
            'avg_buy_time_s': 321.19,
          },
          {
            'item_id': 3,
            'matches': 2300,
            'wins': 1140,
            'losses': 1160,
            'avg_buy_time_s': 1064.5,
          },
        ];
      case 'hero-build-stats':
        return [
          {
            'hero_id': int.parse(uri.queryParameters['hero_ids']!),
            'hero_build_id': 2772,
            'matches': 1150,
            'wins': 617,
            'losses': 533,
          },
        ];
      case 'builds':
        return [
          {
            'num_weekly_favorites': 621,
            'hero_build': {
              'hero_id': int.parse(uri.queryParameters['hero_id']!),
              'hero_build_id': 2772,
              'name': '测试方案',
              'description': '测试备注',
              'last_updated_timestamp':
                  DateTime.now().millisecondsSinceEpoch ~/ 1000,
              'details': {
                'ability_order': {
                  'currency_changes': [
                    for (var repeat = 0; repeat < 2; repeat++) ...[
                      {'ability_id': 1, 'currency_type': 2, 'delta': -1},
                      {'ability_id': 1, 'currency_type': 1, 'delta': -1},
                      {'ability_id': 1, 'currency_type': 1, 'delta': -2},
                    ],
                  ],
                },
                'mod_categories': [
                  {
                    'name': '开局',
                    'mods': [
                      {'ability_id': 2},
                      {'ability_id': 3},
                    ],
                  },
                ],
              },
            },
          },
        ];
    }
    throw StateError('unexpected endpoint');
  }

  @override
  Future<DocumentResponse> fetch(
    PublicResource resource, {
    String? etag,
  }) async {
    requests.add(resource.uri);
    if (offline) throw const ResourceFailure(FailureKind.offline);
    if (resource.uri.path.endsWith('/image') ||
        resource.uri.path.endsWith('.webp')) {
      throw const ResourceFailure(
        FailureKind.unavailable,
        retryAfter: Duration(minutes: 1),
      );
    }
    return DocumentResponse.modified(
      jsonEncode(sample(resource.uri)),
      lifetime: const Duration(hours: 1),
    );
  }
}
