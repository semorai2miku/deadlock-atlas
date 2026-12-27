import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/dashboard.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/desk/rank_icon.dart';
import 'package:luma/src/desk/sidebar.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/l10n/generated/atlas_strings_zh.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';

Future<void> _tap(WidgetTester tester, Finder target) async {
  if (target.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(target.first);
  }
  await tester.pumpAndSettle();
  await tester.tap(target.first);
  await tester.pumpAndSettle();
}

class _PartialNews extends SampleFeeds {
  @override
  Object sample(Uri uri) {
    if (uri.host == 'store.steampowered.com') {
      return {'events': <Object>[]};
    }
    return super.sample(uri);
  }
}

void main() {
  testWidgets('首页按八个入口排列，修改组件、调整顺序和宽度后保存，取消不覆盖布局', (tester) async {
    final prefs = MemoryPreferences();
    final desk = await openAtlas(tester, preferences: prefs);
    expect(Section.values.take(8).map((s) => s.label(AtlasStringsZh())), [
      '首页',
      '我的',
      '搜索',
      '数据',
      '排行',
      'WIKI',
      '出装',
      '更新',
    ]);
    expect(desk.section, Section.home);
    await _tap(tester, find.byKey(const Key('edit-home')));
    await _tap(tester, find.byTooltip('移除个人概览'));
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer();
    addTearDown(pointer.removePointer);
    await pointer.moveTo(
      tester.getCenter(find.byKey(const ValueKey('enabled-leaders'))),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('上移英雄胜率'));
    final leaders = find.byKey(const ValueKey('enabled-leaders'));
    Finder widthAction(String tip) =>
        find.descendant(of: leaders, matching: find.byTooltip(tip));
    await _tap(tester, widthAction('占满一行'));
    expect(widthAction('改为并排'), findsOneWidget);
    expect(find.byTooltip('更新日志占满一行'), findsNothing);
    await _tap(tester, find.byKey(const Key('add-home')));
    await _tap(tester, find.byKey(const ValueKey('add-quickSearch')));
    await _tap(tester, find.byTooltip('保存布局'));
    final layout = (await LocalLibrary(prefs).load()).dashboard;
    expect(layout.blocks.first, HomeBlock.leaders);
    expect(layout.blocks.last, HomeBlock.quickSearch);
    expect(layout.wide, {HomeBlock.leaders});
    expect(find.byKey(const Key('home-profile')), findsNothing);
    await _tap(tester, find.byKey(const Key('edit-home')));
    await _tap(tester, find.byTooltip('恢复默认'));
    await _tap(tester, find.byTooltip('取消编辑'));
    expect(desk.library.dashboard.blocks, layout.blocks);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('清空首页后直接点选组件，保存后原位展示', (tester) async {
    final prefs = MemoryPreferences();
    await LocalLibrary(prefs).save(Library(dashboard: Dashboard([], [])));
    await openAtlas(tester, preferences: prefs);
    await _tap(tester, find.byTooltip('编辑首页'));
    expect(find.byKey(const Key('add-home')), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('add-quickSearch')));
    expect(find.byKey(const Key('add-home')), findsOneWidget);
    await _tap(tester, find.byTooltip('保存布局'));
    expect((await LocalLibrary(prefs).load()).dashboard.blocks, [
      HomeBlock.quickSearch,
    ]);
  });

  testWidgets('添加常用英雄和快捷搜索后，滚轮可以从底部逐格向上返回个人概览', (tester) async {
    final prefs = MemoryPreferences();
    await LocalLibrary(prefs).save(const Library(linkedAccount: 42));
    await openAtlas(tester, preferences: prefs, size: const Size(1180, 575));
    await _tap(tester, find.byKey(const Key('edit-home')));
    for (final block in ['favoriteHeroes', 'quickSearch']) {
      await _tap(tester, find.byKey(const Key('add-home')));
      await _tap(tester, find.byKey(ValueKey('add-$block')));
    }
    await _tap(tester, find.byTooltip('保存布局'));
    final dashboard = find.byKey(const Key('dashboard-scroll'));
    final position = tester
        .state<ScrollableState>(
          find
              .descendant(of: dashboard, matching: find.byType(Scrollable))
              .first,
        )
        .position;
    Future<void> wheel(double dy) async {
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: tester.getCenter(dashboard),
          scrollDelta: Offset(0, dy),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (var step = 0; step < 20 && position.extentAfter > 0; step++) {
      await wheel(120);
    }
    expect(position.pixels, greaterThan(0));
    expect(position.extentAfter, 0);
    expect(
      find.byKey(const ValueKey('home-quickSearch')).hitTestable(),
      findsOneWidget,
    );
    final end = position.pixels;
    for (var step = 0; step < 60 && position.pixels > 0; step++) {
      final before = position.pixels;
      await wheel(-40);
      expect(position.pixels, closeTo((before - 40).clamp(0, end), .01));
      expect(position.maxScrollExtent, closeTo(end, .01));
    }
    expect(position.pixels, 0);
    expect(find.byTooltip('打开我的战绩').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('个人概览、最近对局与我的页面共用已有的战绩', (tester) async {
    final prefs = MemoryPreferences();
    await LocalLibrary(prefs).save(const Library(linkedAccount: 42));
    final feeds = SampleFeeds();
    final desk = await openAtlas(tester, preferences: prefs, sample: feeds);
    await _tap(tester, find.byKey(const ValueKey('home-match-100024')));
    expect(find.text('对局 #100024'), findsOneWidget);
    await _tap(tester, find.byTooltip('返回'));
    await _tap(tester, find.byTooltip('打开我的战绩'));
    expect(desk.section, Section.profile);
    expect(
      feeds.paths.where((r) => r.endsWith('/match-history')),
      hasLength(1),
    );
  });

  testWidgets('英雄榜按版本、段位与模式过滤，所选英雄的装备与统计同步', (tester) async {
    final feeds = SampleFeeds();
    final desk = await openAtlas(tester, sample: feeds);
    desk.select(Section.stats);
    await tester.pumpAndSettle();
    final search = find.byKey(const Key('stats-filter'));
    await tester.enterText(search, 'missing');
    await tester.pumpAndSettle();
    expect(find.text('没有符合条件的英雄'), findsOneWidget);
    await tester.enterText(search, 'chiyan');
    await tester.pumpAndSettle();
    expect(find.text('48.0%'), findsOneWidget);
    expect(find.text('平均购买 05:21'), findsOneWidget);
    await _tap(tester, find.text('扩容弹匣'));
    expect(find.text('物品描述'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('close-item')));
    await tester.pumpAndSettle();
    final current = feeds.requests.lastWhere(
      (r) => r.path.endsWith('hero-stats'),
    );
    expect(current.queryParameters.containsKey('max_unix_timestamp'), isFalse);
    expect(current.queryParameters.containsKey('min_average_badge'), isFalse);
    await _tap(tester, find.byKey(const Key('meta-version')));
    await _tap(tester, find.text('Previous update'));
    await _tap(tester, find.byKey(const Key('meta-rank')));
    await _tap(tester, find.byKey(const ValueKey('rank-tier-9')));
    await _tap(tester, find.byKey(const Key('apply-ranks')));
    await _tap(tester, find.byKey(const Key('meta-mode')));
    await _tap(tester, find.text('天梯').hitTestable());
    final equip = feeds.requests
        .where((r) => r.path.endsWith('item-stats'))
        .last;
    expect(equip.queryParameters['hero_ids'], '1');
    final base = feeds.requests
        .where((r) => r.path.endsWith('hero-stats'))
        .last;
    for (final key in [
      'min_unix_timestamp',
      'max_unix_timestamp',
      'min_average_badge',
      'max_average_badge',
      'match_mode',
    ]) {
      expect(equip.queryParameters[key], isNotNull);
      expect(equip.queryParameters[key], base.queryParameters[key]);
    }
    expect(base.queryParameters['min_average_badge'], '91');
    expect(base.queryParameters['max_average_badge'], '96');
    expect(base.queryParameters['match_mode'], 'ranked');
    expect(
      int.parse(base.queryParameters['max_unix_timestamp']!),
      lessThan(int.parse(current.queryParameters['min_unix_timestamp']!)),
    );
    desk.select(Section.home);
    await tester.pumpAndSettle();
    expect(find.textContaining('幽虚影 · 天梯'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('统计筛选展示左右端点的真实徽章，小段重合时只显示一枚', (tester) async {
    final desk = await openAtlas(tester);
    desk.select(Section.stats);
    await tester.pumpAndSettle();
    final button = find.byKey(const Key('meta-rank'));
    final left = find.byKey(const Key('rank-lower'));
    final right = find.byKey(const Key('rank-upper'));
    final icons = find.descendant(of: button, matching: find.byType(RankIcon));
    expect(icons, findsNWidgets(2));
    expect(tester.widget<RankIcon>(left).rank.tier, 1);
    expect(tester.widget<RankIcon>(right).rank.tier, 11);
    for (final span in [
      RankSpan(91, 116),
      RankSpan(84, 114),
      RankSpan.tier(10),
      RankSpan(92, 95),
    ]) {
      desk.statistics.selectRanks(span);
      await tester.pumpAndSettle();
      expect(tester.widget<RankIcon>(left).rank.badge, span.low);
      expect(tester.widget<RankIcon>(right).rank.badge, span.high);
      final label = find.descendant(
        of: button,
        matching: find.text(span.label),
      );
      expect(tester.getRect(left).right, lessThan(tester.getRect(label).left));
      expect(
        tester.getRect(right).left,
        greaterThan(tester.getRect(label).right),
      );
      expect(tester.getRect(button).contains(tester.getCenter(right)), isTrue);
      // 该测试数据源不提供图片，双端在断网回退后也必须保持可见。
      expect(
        find.descendant(
          of: button,
          matching: find.byIcon(Icons.military_tech_outlined),
        ),
        findsNWidgets(2),
      );
    }
    desk.statistics.selectRanks(RankSpan(94, 94));
    await tester.pumpAndSettle();
    expect(icons, findsOneWidget);
    expect(tester.widget<RankIcon>(left).rank.badge, 94);
    expect(right, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('快速换向跟随当前坐标，不重建未选快捷项，释放后对齐最近一档', (tester) async {
    final sample = SampleFeeds();
    final desk = await openAtlas(tester, sample: sample);
    desk.select(Section.stats);
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const Key('meta-rank')));
    final bar = find.byType(RangeSlider);
    final tier = find.byKey(const ValueKey('rank-tier-5'));
    final original = tester.widget<ChoiceChip>(tier);
    final box = tester.getRect(bar);
    final start = box.centerLeft + const Offset(24, 0);
    final gesture = await tester.startGesture(start);
    final stats = sample.paths.where((p) => p.endsWith('hero-stats')).length;
    bool sawFraction = false;
    double last = 0;
    for (var i = 0; i < 32; i++) {
      final ratio = i.isEven ? .731 : .223;
      await gesture.moveTo(start + Offset((box.width - 48) * ratio, 0));
      await tester.pump(const Duration(milliseconds: 8));
      last = tester.widget<RangeSlider>(bar).values.start;
      expect(last, closeTo(65 * ratio, 2));
      sawFraction |= last != last.roundToDouble();
      expect(tester.widget<ChoiceChip>(tier), same(original));
    }
    expect(sawFraction, isTrue);
    await gesture.up();
    await tester.pump();
    expect(tester.widget<RangeSlider>(bar).values.start, last.round());
    expect(
      sample.paths.where((p) => p.endsWith('hero-stats')),
      hasLength(stats),
    );
    await _tap(tester, find.byKey(const Key('apply-ranks')));
    expect(desk.statistics.ranks.low, PlayerRank.badgeAt(last.round()));
    expect(tester.takeException(), isNull);
  });

  testWidgets('双端滑块可分别拖动、取消和精调到同一小段，应用前不发送请求', (tester) async {
    final sample = SampleFeeds();
    final desk = await openAtlas(tester, sample: sample);
    desk.select(Section.stats);
    await tester.pumpAndSettle();
    final button = find.byKey(const Key('meta-rank'));
    await _tap(tester, button);
    final bar = find.byType(RangeSlider);
    RangeValues values() => tester.widget<RangeSlider>(bar).values;
    final initialRequests = sample.paths
        .where((p) => p.endsWith('hero-stats'))
        .length;
    expect(tester.widget<RangeSlider>(bar).divisions, isNull);
    expect(tester.widget<RangeSlider>(bar).max, 65);
    expect(values(), const RangeValues(0, 65));
    final box = tester.getRect(bar);
    await tester.dragFrom(
      box.centerLeft + const Offset(24, 0),
      const Offset(107, 0),
    );
    await tester.pumpAndSettle();
    final left = values().start;
    expect(left, greaterThan(0));
    expect(values().end, 65);
    await tester.dragFrom(
      box.centerRight - const Offset(24, 0),
      const Offset(-97, 0),
    );
    await tester.pumpAndSettle();
    expect(values().start, left);
    expect(values().end, inExclusiveRange(left, 65));
    await _tap(tester, find.text('取消'));
    expect(desk.statistics.ranks.all, isTrue);
    await _tap(tester, button);
    await _tap(tester, find.byKey(const ValueKey('rank-tier-9')));
    await _tap(tester, find.byTooltip('提高最低段位'));
    for (var i = 0; i < 4; i++) {
      await _tap(tester, find.byTooltip('降低最高段位'));
    }
    expect(values(), const RangeValues(49, 49));
    expect(
      sample.paths.where((p) => p.endsWith('hero-stats')),
      hasLength(initialRequests),
    );
    await _tap(tester, find.byKey(const Key('apply-ranks')));
    final applied = sample.requests.lastWhere(
      (u) => u.path.endsWith('hero-stats'),
    );
    expect(applied.queryParameters['min_average_badge'], '92');
    expect(applied.queryParameters['max_average_badge'], '92');
    expect(desk.statistics.ranks.label, '幽虚影 II');
    expect(tester.takeException(), isNull);
  });

  testWidgets('小窗口通过紧凑筛选切换版本和自选段位', (tester) async {
    final desk = await openAtlas(tester, size: const Size(340, 360));
    desk.select(Section.stats);
    await tester.pumpAndSettle();
    final filters = find.byKey(const Key('compact-statistics'));
    await _tap(tester, filters);
    await _tap(tester, find.textContaining('游戏版本  ·'));
    await _tap(tester, find.text('Previous update'));
    await _tap(tester, filters);
    await _tap(tester, find.text('段位  ·  全部段位').hitTestable());
    await _tap(tester, find.byKey(const ValueKey('rank-tier-9')));
    await _tap(tester, find.byTooltip('提高最低段位'));
    await _tap(tester, find.byKey(const Key('apply-ranks')));
    expect(desk.statistics.ranks.low, 92);
    expect(desk.statistics.ranks.high, 96);
    await _tap(tester, filters);
    expect(
      tester.widget<RankIcon>(find.byKey(const Key('rank-lower'))).rank.badge,
      92,
    );
    expect(
      tester.widget<RankIcon>(find.byKey(const Key('rank-upper'))).rank.badge,
      96,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('同一时间线本地检索中英文，切换语言不另发请求', (tester) async {
    final sample = SampleFeeds();
    final desk = await openAtlas(tester, sample: sample);
    desk.select(Section.updates);
    await tester.pumpAndSettle();
    final count = sample.requests.length;
    expect(find.text('中文专栏'), findsNothing);
    expect(find.text('Steam 官方中文'), findsOneWidget);
    final search = find.byKey(const Key('update-search'));
    await tester.enterText(search, 'sample patch');
    await tester.pumpAndSettle();
    expect(find.textContaining('预览内容'), findsWidgets);
    await _tap(tester, find.text('对照英文'));
    await _tap(tester, find.text('阅读中文'));
    await tester.enterText(search, '技能的基础冷却');
    await tester.pumpAndSettle();
    expect(find.textContaining('预览内容'), findsWidgets);
    expect(sample.requests, hasLength(count));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Steam 不可用时仍能浏览版本目录中的公告原文', (tester) async {
    final source = _PartialNews();
    final desk = await openAtlas(tester, sample: source);
    desk.select(Section.updates);
    await tester.pumpAndSettle();
    expect(find.textContaining('Sample patch'), findsWidgets);
    expect(find.textContaining('Steam 暂不可用'), findsOneWidget);
    expect(find.text('对照英文'), findsNothing);
    expect(find.text('已保存在本机'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('宽窗切换中文和官方，窄窗从更多页面打开一条更新', (tester) async {
    final sample = SampleFeeds();
    final desk = await openAtlas(tester, sample: sample);
    desk.select(Section.updates);
    await tester.pumpAndSettle();
    expect(find.textContaining('预览内容'), findsWidgets);
    expect(find.text('Game Update'), findsNothing);
    await _tap(tester, find.text('对照英文'));
    expect(find.text('Game Update'), findsOneWidget);
    expect(find.textContaining('Sample patch'), findsWidgets);
    await _tap(tester, find.text('查看原文'));
    expect(find.text('无法打开浏览器'), findsOneWidget);
    await _tap(tester, find.text('关闭'));
    tester.view.physicalSize = const Size(450, 610);
    desk.select(Section.home);
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const Key('more-pages')));
    await _tap(tester, find.text('更新').hitTestable());
    expect(find.text('节日商店与平衡性调整'), findsOneWidget);
    await _tap(tester, find.text('节日商店与平衡性调整'));
    expect(find.text('更新详情'), findsOneWidget);
    for (final endpoint in [
      '/v2/patches',
      '/events/ajaxgetpartnereventspageable/',
    ]) {
      expect(sample.paths.where((p) => p == endpoint), hasLength(1));
    }
    expect(tester.takeException(), isNull);
  });
}
