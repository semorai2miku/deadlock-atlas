import 'package:luma/src/atlas/catalog.dart';

import '../test/support/sample_feeds.dart';

/// 仅给演示数据匹配已缓存的素材。截图中没有真实用户或真实比赛数据。
class PreviewFeeds extends SampleFeeds {
  ItemCatalog? catalog;
  @override
  Object sample(Uri uri) {
    if (uri.path.endsWith('/hero-build-stats') && catalog != null) {
      return [
        for (var i = 0; i < 15; i++)
          {
            'hero_id': int.parse(uri.queryParameters['hero_ids']!),
            'hero_build_id': 2772 + i,
            'matches': 3500 - i * 100,
            'players': 360 - i * 10,
            'wins': 1865 - i * 50,
            'losses': 1635 - i * 50,
          },
      ];
    }
    final input = super.sample(uri);
    if (uri.path.endsWith('/steam') && input is List && input.length > 24) {
      const names = [
        'Northstar',
        '白昼航线',
        'Orbit',
        'Silver Pine',
        '拾光',
        'Violet Shift',
        'Cloud Nine',
        '云栖',
        'Tempo',
        'Daybreak',
        '浅滩',
        'Ink & Steel',
        'Nami',
        '慢速巡航',
        'Chroma',
      ];
      return [
        for (final (i, player) in input.indexed)
          {
            ...(player as Map<String, dynamic>),
            if (i < names.length) 'personaname': names[i],
          },
      ];
    }
    if (uri.path.endsWith('/steam') && input is List && input.length == 1) {
      return [
        {
          ...(input.single as Map<String, dynamic>),
          'avatarmedium': 'https://avatars.steamstatic.com/fef49e7fa7e1997310d705b2a6158ff8dc1cdfeb_medium.jpg',
        },
      ];
    }
    if (uri.path.endsWith('/steam') &&
        uri.queryParameters['account_ids'] == '77,78,79') {
      return [
        for (final (index, name) in ['Aldebaran', '猎户座', 'Sierra'].indexed)
          {'account_id': 77 + index, 'personaname': name},
      ];
    }
    if (uri.path.endsWith('/players/rank') &&
        uri.queryParameters['account_ids'] == '77,78,79') {
      return [
        for (final (index, badge) in [115, 82, 91].indexed)
          {'account_id': 77 + index, 'badge': badge},
      ];
    }
    final items = catalog;
    if (items == null || items.shop.length < 30) return input;
    if (uri.path.endsWith('/builds')) {
      final hero = int.parse(uri.queryParameters['hero_id'] ?? '1');
      return [
        for (final (i, title) in [
          'Billy / Spirit & sustain',
          'Gun Billy – Fast reload',
          'Flex • 先锋',
          for (var n = 4; n <= 15; n++) 'Community build $n',
        ].indexed)
          {
            'num_favorites': 621 - i * 37,
            'hero_build': {
              'hero_id': hero,
              'hero_build_id': 2772 + i,
              'author_account_id': 77 + (i % 3),
              'name': title,
              'description': '示例方案',
              'last_updated_timestamp':
                  DateTime.now().millisecondsSinceEpoch ~/ 1000 - i * 86400,
              'details': {
                'mod_categories': [
                  {
                    'name': 'Start',
                    'mods': [
                      for (final item in items.shop.skip((i % 3) * 6).take(6))
                        {'ability_id': item.id},
                    ],
                  },
                  for (final (k, group) in ['Core', 'Flex'].indexed)
                    {
                      'name': group,
                      'optional': k == 1,
                      'mods': [
                        for (final item
                            in items.shop
                                .skip((i % 3) * 5 + 10 + k * 7)
                                .take(5 + k))
                          {'ability_id': item.id},
                      ],
                    },
                ],
              },
            },
          },
      ];
    }
    if (uri.path.endsWith('/item-stats')) {
      return [
        for (final (i, item) in items.shop.take(18).indexed)
          {
            'item_id': item.id,
            'matches': 4800 - i * 208,
            'wins': 2486 - i * 110 + (i * 23) % 170,
            'losses': 2314 - i * 98 - (i * 23) % 170,
            'avg_buy_time_s': 248 + i * 43,
          },
      ];
    }
    if (uri.path.endsWith('/metadata') &&
        uri.queryParameters['include_player_items'] == 'true') {
      final lookup = {
        1: items.byName['ability_incendiary_projectile']?.id,
        2: items.shop.where((v) => v.name == '扩容弹匣').firstOrNull?.id,
        3: items.shop.where((v) => v.name == '快手连发').firstOrNull?.id,
      };
      final match = (input as List).first as Map<String, dynamic>;
      for (final p in (match['players'] as List).cast<Map<String, dynamic>>()) {
        if (p['hero_id'] == 1) {
          final skills = [
            for (final key in [
              'ability_incendiary_projectile',
              'ability_flame_dash',
              'ability_afterburn',
              'ability_fire_bomb',
            ])
              ?items.byName[key]?.id,
          ];
          if (skills.length == 4) {
            // 示意一场完整的解锁和升级顺序，在 8:56 同秒移除材料并获得新装备。
            const order = [0, 2, 1, 0, 1, 3, 2, 0, 0, 3, 2, 1, 2, 3, 1, 3];
            const times = [
              0,
              95,
              150,
              206,
              303,
              342,
              387,
              464,
              531,
              733,
              890,
              1020,
              1215,
              1338,
              1491,
              1580,
            ];
            final unlocked = <int>{};
            p['items'] = [
              for (final (i, slot) in order.indexed)
                {
                  'item_id': skills[slot],
                  'game_time_s': times[i],
                  'upgrade_id': unlocked.add(slot) ? 0 : i + 1,
                },
              for (final (i, name) in [
                '扩容弹匣',
                '秘术爆发',
                '耐力补给',
                '灵力扩增',
                '高速弹',
                '额外生命',
                '巨型弹匣',
                '秘术扩张',
                '火力渐升',
                '动能冲刺',
                '子弹回复',
                '高速装填',
                '灵力高涨',
              ].indexed)
                if (items.shop.where((item) => item.name == name).firstOrNull
                    case final item?)
                  {
                    'item_id': item.id,
                    'game_time_s': [
                      85,
                      193,
                      221,
                      314,
                      389,
                      488,
                      536,
                      624,
                      777,
                      864,
                      929,
                      1241,
                      1458,
                    ][i],
                    if (i == 0) 'sold_time_s': 536,
                  },
            ];
            continue;
          }
        }
        final changes = (p['items'] as List).cast<Map<String, dynamic>>();
        for (final row in changes) {
          row['item_id'] = lookup[row['item_id']] ?? row['item_id'];
        }
        for (final (index, entry) in items.shop.skip(3).take(9).indexed) {
          changes.add(<String, int>{
            'item_id': entry.id,
            'game_time_s': 651 + index * 104,
          });
        }
      }
    }
    return input;
  }
}
