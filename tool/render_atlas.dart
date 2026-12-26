// 手动导出独立渲染树。示例玩家和比赛不使用本机账号，默认不联网。
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../test/support/atlas_host.dart';
import 'record_dashboard.dart';
import 'render_previews.dart' show loadWindowsFonts;

/// 仅给演示数据匹配已缓存的素材。截图中没有真实用户或真实比赛数据。
class _PreviewFeeds extends SampleFeeds {
  ItemCatalog? catalog;
  @override
  Object sample(Uri uri) {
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
    final items = catalog;
    if (items == null || items.shop.length < 30) return input;
    if (uri.path.endsWith('/builds')) {
      final hero = int.parse(uri.queryParameters['hero_id']!);
      return [
        for (final (i, title) in [
          '灵活对线 · 灵力消耗',
          '持续输出 · 快速换弹',
          '节奏推进 · 团队续航',
        ].indexed)
          {
            'num_weekly_favorites': 621 - i * 153,
            'hero_build': {
              'hero_id': hero,
              'hero_build_id': 2772 + i,
              'name': title,
              'description': '示例方案',
              'last_updated_timestamp':
                  DateTime.now().millisecondsSinceEpoch ~/ 1000 - i * 86400,
              'details': {
                'mod_categories': [
                  {
                    'name': '开局',
                    'mods': [
                      for (final item in items.shop.skip(i * 6).take(8))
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

void main() {
  testWidgets('Windows 版界面快照', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    debugDisableShadows = false;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      debugDisableShadows = true;
    });
    await tester.runAsync(loadWindowsFonts);
    final key = GlobalKey();
    final documents = MemoryDocuments();
    final icons = File('build/preview-icons.json');
    if (icons.existsSync()) {
      final source =
          jsonDecode(icons.readAsStringSync()) as Map<String, dynamic>;
      final now = DateTime.now().toUtc();
      for (final entry in source.entries) {
        documents.values[entry.key] = CachedDocument(
          body: entry.value as String,
          checkedAt: now,
          expiresAt: now.add(const Duration(hours: 1)),
          lifetime: const Duration(hours: 1),
        );
      }
    }
    final samples = _PreviewFeeds()..rankedPlayers = 207;
    final desk = await openAtlas(
      tester,
      key: key,
      documents: documents,
      sample: samples,
    );
    if (icons.existsSync()) {
      samples.catalog = await tester.runAsync(
        () async => (await desk.api.items().open().last).value,
      );
    }
    Future<void> shot(String name) async {
      // 首帧订阅资料后让真实 isolate 的 Future 有机会返回，再等待界面动画结束。
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 80));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 115)),
        );
      }
      await tester.pumpAndSettle();
      final box = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
      await tester.runAsync(() async {
        final image = await box.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        final file = File('build/atlas-previews/$name.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes!.buffer.asUint8List());
      });
      expect(tester.takeException(), isNull, reason: name);
    }

    Future<void> leaders() async {
      desk.select(Section.leaderboard);
      await shot('ranks-global');
      await tester.tap(find.text('英雄排行'));
      await shot('ranks-hero');
    }

    if (const bool.fromEnvironment('ATLAS_PREVIEW_LEADERS')) {
      await tester.tap(find.byTooltip('深色'));
      await leaders();
      tester.view.physicalSize = const Size(1400, 930);
      await shot('ranks-wide');
      tester.view.physicalSize = const Size(840, 620);
      await shot('ranks-medium');
      tester.view.physicalSize = const Size(480, 760);
      await shot('ranks-small');
      return;
    }
    if (const bool.fromEnvironment('ATLAS_PREVIEW_PLAYBACK')) {
      await desk.change((l) => l.link(42));
      await tester.tap(find.byTooltip('深色'));
      desk.select(Section.profile);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('match-100024')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('report-inspect-0')));
      await shot('playback-final');
      final bar = find.byKey(const Key('loadout-slider'));
      tester.widget<Slider>(bar).onChanged!(613);
      await shot('playback');
      tester.view.physicalSize = const Size(1340, 980);
      await shot('playback-wide');
      return;
    }
    if (const bool.fromEnvironment('ATLAS_PREVIEW_ITEMS')) {
      await tester.tap(find.byTooltip('深色'));
      await tester.pumpAndSettle();
    } else {
      await shot('welcome');
      desk.select(Section.matches);
      await shot('search');
      desk.select(Section.profile);
      await shot('connect');
      await desk.change((l) => l.link(42));
      await shot('profile');
      desk.select(Section.home);
      await shot('home');
      await tester.tap(find.byKey(const Key('edit-home')));
      await shot('customize');
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      desk.viewPlayer(42);
      await shot('matches');
      await tester.tap(find.byKey(const Key('match-100024')));
      tester.view.physicalSize = const Size(1340, 980);
      await shot('match');
      await tester.tap(find.text('装备与技能'));
      await shot('loadout');
      tester.widget<Slider>(find.byKey(const Key('loadout-slider'))).onChanged!(
        613,
      );
      await shot('loadout-middle');
      await tester.tap(find.text('经济与伤害'));
      await shot('trend');
      await tester.tap(find.text('时间线'));
      await shot('timeline');
      tester.view.physicalSize = const Size(1180, 800);
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      desk.select(Section.profile);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('深色'));
      await shot('dark');
      desk.select(Section.home);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit-home')));
      await shot('edit-dark');
      if (const bool.fromEnvironment('ATLAS_PREVIEW_MOTION')) {
        await recordDashboard(tester, key);
      }
      final origin = tester.getCenter(
        find.byKey(const ValueKey('enabled-recent')),
      );
      final destination = tester.getCenter(
        find.byKey(const ValueKey('enabled-leaders')),
      );
      final drag = await tester.startGesture(origin);
      await drag.moveBy(const Offset(24, 0));
      await tester.pump();
      await drag.moveTo(
        Offset.lerp(origin, destination, .60)! + const Offset(0, -36),
      );
      await shot('snap');
      await drag.up();
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      desk.select(Section.profile);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sidebar-toggle')));
      await shot('collapsed');
      await tester.tap(find.byKey(const Key('filter-mode')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('天梯').hitTestable().first);
      await shot('filtered');
      await tester.tap(find.byKey(const Key('sidebar-toggle')));
      await tester.pumpAndSettle();
      desk.select(Section.stats);
      await shot('stats');
      await tester.tap(find.byKey(const Key('meta-rank')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('幽虚影及以上'));
      await shot('ranks');
      await tester.tap(find.byKey(const Key('apply-ranks')));
      await shot('stats-range');
      await leaders();
      await tester.pumpAndSettle();
      desk.select(Section.guides);
      await shot('guides');
      await tester.tap(find.byKey(const Key('guide-hero')));
      await shot('guide-menu');
      await tester.tapAt(const Offset(3, 3));
      await tester.pumpAndSettle();
      desk.select(Section.updates);
      await shot('updates');
    }
    desk.select(Section.catalog);
    await shot('catalog');
    await tester.tap(find.text('物品'));
    await shot('items');
    Future<void> itemPreview(String item, String name) async {
      final tile = find
          .byWidgetPredicate((w) => w is Text && w.data == item)
          .hitTestable();
      if (tile.evaluate().isEmpty) return;
      await tester.tap(tile.first);
      await shot(name);
      await tester.tap(find.byKey(const Key('close-item')));
      await tester.pumpAndSettle();
    }

    await itemPreview('火力渐升', 'item-detail');
    await itemPreview('先发强袭', 'item-components');
    tester.view.physicalSize = const Size(1580, 940);
    await shot('items-wide');
    tester.view.physicalSize = const Size(1180, 800);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('浅色'));
    await shot('items-light');
    await tester.enterText(find.byKey(const Key('item-search')), '英雄光环');
    await tester.pumpAndSettle();
    await itemPreview('英雄光环', 'item-active');
    await tester.enterText(find.byKey(const Key('item-search')), '');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('深色'));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(406, 720);
    await shot('items-narrow');
    tester.view.physicalSize = const Size(1180, 800);
    await tester.pumpAndSettle();
    desk.select(Section.settings);
    await shot('settings');
  }, skip: !Platform.isWindows);
}
