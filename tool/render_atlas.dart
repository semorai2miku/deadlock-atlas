// 手动导出独立渲染树。示例玩家和比赛不使用本机账号，默认不联网。
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/app/appearance_controller.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/atlas/private_build.dart';
import 'package:luma/src/atlas/release.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/atlas_storage/wiki_archive.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../test/support/atlas_host.dart';
import '../test/support/field_data.dart';
import '../test/support/wiki_data.dart';
import 'preview_feeds.dart';
import 'record_dashboard.dart';
import 'render_previews.dart' show loadWindowsFonts;

class _PreviewDrafts implements DraftGateway {
  @override
  Future<PendingDraft> prepare(PrivateBuild build) async =>
      PendingDraft(42, () async => throw StateError('Preview is read only'));
}

void main() {
  testWidgets('异锁图鉴界面快照', (tester) async {
    const phone = bool.fromEnvironment('ATLAS_PREVIEW_ANDROID');
    debugDefaultTargetPlatformOverride = phone
        ? TargetPlatform.android
        : TargetPlatform.windows;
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
    final samples = PreviewFeeds()..rankedPlayers = 607;
    final wiki = WikiArchive.open('assets/wiki/atlas.sqlite')!;
    addTearDown(wiki.close);
    const guide = bool.fromEnvironment('ATLAS_PREVIEW_WIKI');
    const previewUpdate = bool.fromEnvironment('ATLAS_PREVIEW_RELEASE');
    seedGuide(documents, wiki);
    final desk = await openAtlas(
      tester,
      key: key,
      size: phone ? const Size(390, 844) : const Size(1180, 800),
      supportsSteam: !phone,
      installed: previewUpdate ? '0.7.3' : null,
      checkRelease: previewUpdate
          ? () async => AppRelease.fromJson({
              'tag_name': 'v0.7.4',
              'draft': false,
              'prerelease': false,
              'body': '## 本版变化\n\n- Android 首版支持战绩、排行、WIKI 和社区出装。滑动底栏切页，首页和更多固定，中间可拖动换位。\n- Windows 自动定位已有安装，修复从 0.7.3 升级后程序缺失、快捷方式失效的问题。\n- 已关联的 Steam 账号暂无公开对局时，保留玩家信息、刷新和更换账号入口。',
              'assets': [
                {
                  'name': 'Deadlock-Atlas-0.7.4-Setup-x64.exe',
                  'size': 120,
                  'state': 'uploaded',
                },
              ],
            })
          : null,
      documents: documents,
      sample: samples,
      wiki: wiki,
      checkWiki: () async => WikiCheck.current,
      drafts: phone ? null : _PreviewDrafts(),
      copyImage: phone ? null : (_) async => true,
    );
    samples.catalog = await tester.runAsync(
      () async => (await desk.api.items().open().last).value,
    );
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

    Future<void> mode(AppearanceMode mode) async {
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
        listen: false,
      );
      final prefs = container.read(appearanceProvider).requireValue.value;
      await container
          .read(appearanceProvider.notifier)
          .apply(prefs.copyWith(mode: mode));
      await tester.pumpAndSettle();
    }

    if (const bool.fromEnvironment('ATLAS_PREVIEW_PAGING')) {
      await desk.change((library) => library.link(42));
      desk.select(Section.profile);
      await shot('windows-history');
      tester.view.physicalSize = const Size(1330, 900);
      await shot('dark');
      await tester.tap(find.byKey(const Key('filter-size')));
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(
              of: find.byKey(const Key('luma-options')),
              matching: find.textContaining('50'),
            )
            .hitTestable()
            .first,
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const Key('history-scroll')),
        const Offset(0, -380),
      );
      await shot('windows-history-scroll');
      desk.select(Section.leaderboard);
      await shot('windows-ladder');
      desk.select(Section.guides);
      await shot('windows-builds');
      return;
    }
    if (phone) {
      await desk.change((library) => library.link(42));
      await tester.tap(find.byKey(const Key('edit-home')));
      await shot('android-home-edit');
      await tester.tap(find.byKey(const Key('save-home')));
      await tester.pumpAndSettle();
      desk.select(Section.profile);
      await shot('android-profile');
      await tester.drag(
        find.byKey(const Key('history-scroll')),
        const Offset(0, -950),
      );
      await shot('android-history-end');
      desk.select(Section.leaderboard);
      await shot('android-ladder');
      desk.select(Section.settings);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit-bottom-navigation')));
      await shot('android-navigation');
      await tester.tap(find.byKey(const Key('nav-done')));
      await tester.pumpAndSettle();
      desk.select(Section.guides);
      await shot('android-builds');
      return;
    }

    if (const bool.fromEnvironment('ATLAS_PREVIEW_EMPTY_HISTORY')) {
      samples.games = 0;
      await desk.change((library) => library.link(42));
      await shot('no-games-home');
      desk.select(Section.profile);
      await shot('no-games-profile');
      tester.view.physicalSize = const Size(400, 510);
      await mode(AppearanceMode.light);
      await shot('no-games-narrow');
      return;
    }

    if (previewUpdate) {
      await shot('update-available');
      tester.view.physicalSize = const Size(420, 450);
      await mode(AppearanceMode.light);
      await shot('update-small');
      return;
    }

    if (const bool.fromEnvironment('ATLAS_PREVIEW_ABOUT')) {
      await mode(AppearanceMode.dark);
      desk.select(Section.about);
      await shot('about');
      await mode(AppearanceMode.light);
      await shot('about-light');
      return;
    }
    Future<void> leaders() async {
      desk.select(Section.leaderboard);
      await shot('ranks-global');
      await tester.tap(find.byKey(const Key('ladder-region')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ladder-region-asia')));
      await shot('asia');
      await tester.tap(find.byKey(const Key('ladder-region')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ladder-region-null')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('英雄排行'));
      await shot('ranks-hero');
    }

    if (const bool.fromEnvironment('ATLAS_PREVIEW_BUILDS')) {
      await mode(AppearanceMode.dark);
      desk.showBuilds(72);
      await shot('community-list');
      await tester.tap(find.byKey(const ValueKey('community-guide-2772')));
      final communitySize = tester.view.physicalSize;
      tester.view.physicalSize = const Size(1290, 1100);
      await shot('community-detail');
      await tester.tap(find.byKey(const Key('bookmark-72-2772')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      tester.view.physicalSize = communitySize;
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('saved-guides')));
      await shot('community-favorites');
      await tester.tap(find.byKey(const Key('saved-copies')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('stored-true-72-2772')));
      await shot('community-editor');
      await tester.tap(find.byKey(const Key('add-items-0')));
      await shot('community-shop');
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(426, 832);
      await shot('community-small');
      await mode(AppearanceMode.light);
      await tester.tap(find.byKey(const Key('export-guide')));
      await shot('community-confirm');
      return;
    }
    if (const bool.fromEnvironment('ATLAS_PREVIEW_DASHBOARD')) {
      await mode(AppearanceMode.dark);
      await desk.change((l) => l.link(42));
      await shot('home-dark');
      await tester.tap(find.byKey(const Key('edit-home')));
      await shot('edit-dark');
      if (const bool.fromEnvironment('ATLAS_PREVIEW_MOTION')) {
        await recordDashboard(tester, key);
      }
      await tester.tap(find.byKey(const Key('add-home')));
      await shot('home-add');
      return;
    }
    if (const bool.fromEnvironment('ATLAS_PREVIEW_MAP')) {
      Future<void> tap(String id) async {
        await tester.tap(find.byKey(ValueKey(id)));
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();
      }

      const path = String.fromEnvironment('ATLAS_REPLAY_FIXTURE');
      const match = int.fromEnvironment('ATLAS_REPLAY', defaultValue: 71234);
      seedReplay(
        documents,
        id: match,
        source: path.isEmpty ? null : File(path).readAsStringSync(),
      );
      await mode(AppearanceMode.dark);
      tester.view.physicalSize = const Size(1380, 960);
      desk.select(Section.catalog);
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await tester.pumpAndSettle();
      await tap('wiki-map');
      await shot('map-field');
      await tap('field-plan');
      await tap('plan-position');
      final origin = tester.getCenter(find.byKey(const Key('field-surface')));
      await tester.tapAt(origin + const Offset(-92, 74));
      await tester.pumpAndSettle();
      await tap('plan-team-1');
      await tester.tapAt(origin + const Offset(110, -146));
      await tester.pumpAndSettle();
      await tap('plan-mark');
      await tester.tapAt(origin + const Offset(-199, -72));
      await tester.pumpAndSettle();
      await tap('plan-route');
      final stroke = await tester.startGesture(origin + const Offset(80, -120));
      for (final delta in const [
        Offset(64, -99),
        Offset(37, -84),
        Offset(0, -82),
        Offset(-32, -95),
        Offset(-67, -100),
        Offset(-104, -87),
        Offset(-138, -55),
        Offset(-163, -49),
      ]) {
        await stroke.moveTo(origin + delta);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await stroke.up();
      await tester.pumpAndSettle();
      await tap('plan-step-4');
      await shot('map-tactics');
      await tap('field-replay');
      await tester.enterText(
        find.byKey(const Key('field-match')),
        match.toString(),
      );
      await tap('field-find');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await tester.pumpAndSettle();
      await tap('next-death');
      await shot('map-replay');
      tester.view.physicalSize = const Size(760, 580);
      await mode(AppearanceMode.light);
      await shot('map-small');
      return;
    }
    if (guide) {
      Future<void> tap(String id) async {
        await tester.tap(find.byKey(ValueKey(id)));
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 160)),
        );
        await tester.pumpAndSettle();
      }

      await mode(AppearanceMode.dark);
      desk.select(Section.catalog);
      await shot('wiki-list');
      tester.view.physicalSize = const Size(1380, 960);
      await tester.pumpAndSettle();
      await tester.tap(find.text('火力渐升').hitTestable().first);
      await shot('wiki-item');
      await tap('wiki-heroes');
      await tester.enterText(
        find.byKey(const Key('wiki-hero-search')),
        'Billy',
      );
      await tester.pumpAndSettle();
      await tap('wiki-hero-72');
      await tester.enterText(find.byKey(const Key('wiki-hero-search')), '');
      await shot('wiki-billy');
      await tester.tap(find.text('主武器'));
      await shot('wiki-weapon');
      await tester.tap(find.text('主武器'));
      tester.view.physicalSize = const Size(456, 830);
      await shot('wiki-compact');
      tester.view.physicalSize = const Size(1270, 820);
      await tester.pumpAndSettle();
      await tap('wiki-map');
      await shot('wiki-resources');
      await tap('field-guide');
      await tap('wiki-topic-midboss');
      await shot('wiki-map');
      await mode(AppearanceMode.light);
      await tap('wiki-combat');
      if (const bool.fromEnvironment('ATLAS_EXAMPLES')) {
        tester.view.physicalSize = const Size(1490, 968);
        await shot('wiki-comparison');
        await tap('wiki-topic-resists');
        await shot('wiki-resists');
        await tap('wiki-topic-skills');
        await tap('ap-tier-1');
        await shot('wiki-skills');
        await tap('wiki-match');
        await tap('wiki-topic-shop');
        await shot('wiki-recipe');
        await tap('wiki-map');
        await tap('wiki-topic-camps');
        await shot('wiki-locations');
        await tap('wiki-combat');
        tester.view.physicalSize = const Size(1270, 820);
        await tester.pumpAndSettle();
      }
      await tap('wiki-topic-melee');
      await shot('wiki-combat');
      tester.view.physicalSize = const Size(410, 680);
      await shot('wiki-combat-small');
      tester.view.physicalSize = const Size(1270, 880);
      await tester.pumpAndSettle();
      await tap('wiki-items');
      await shot('wiki-item-light');
      tester.view.physicalSize = const Size(410, 680);
      await shot('wiki-item-compact');
      tester.view.physicalSize = const Size(1270, 820);
      await tester.pumpAndSettle();
      await tap('wiki-match');
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
        listen: false,
      );
      final settings = container.read(appearanceProvider).requireValue.value;
      await container
          .read(appearanceProvider.notifier)
          .apply(settings.copyWith(language: AppLanguage.en));
      await shot('wiki-modes-en');
      return;
    }
    if (const bool.fromEnvironment('ATLAS_PREVIEW_LEADERS')) {
      await mode(AppearanceMode.dark);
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
      await mode(AppearanceMode.dark);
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
      await mode(AppearanceMode.dark);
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
      await tester.tap(find.byTooltip('取消编辑'));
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
      tester.view.physicalSize = const Size(1315, 893);
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      desk.select(Section.profile);
      await tester.pumpAndSettle();
      await mode(AppearanceMode.dark);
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
      await tester.tap(find.byTooltip('取消编辑'));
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
    await shot('items-first');
    await tester.tap(find.text('英雄'));
    await shot('catalog');
    await tester.tap(find.text('物品'));
    await shot('items');
    Future<void> itemPreview(String item, String name) async {
      final tile = find
          .byWidgetPredicate((w) => w is Text && w.data == item)
          .hitTestable();
      expect(tile, findsWidgets, reason: '缺少物品预览：$item');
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
    await mode(AppearanceMode.light);
    await shot('items-light');
    await tester.enterText(find.byKey(const Key('item-search')), '英雄光环');
    await tester.pumpAndSettle();
    await itemPreview('英雄光环', 'item-active');
    await tester.enterText(find.byKey(const Key('item-search')), '');
    await tester.pumpAndSettle();
    await mode(AppearanceMode.dark);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(406, 720);
    await shot('items-narrow');
    tester.view.physicalSize = const Size(1180, 800);
    await tester.pumpAndSettle();
    desk.select(Section.settings);
    await shot('settings');
    await tester.tap(find.text('外观'));
    await shot('appearance');
    await tester.tap(find.byKey(const ValueKey('tint-purple')));
    await shot('purple');
    await tester.tap(find.byTooltip('自定义颜色'));
    await shot('color-picker');
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('重置主题色彩'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('本地数据'));
    await shot('storage');
    desk.select(Section.about);
    await shot('about');
  }, skip: !Platform.isWindows);
}
