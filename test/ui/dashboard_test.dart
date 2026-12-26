import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/dashboard.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/desk/rank_icon.dart';
import 'package:luma/src/desk/sidebar.dart';
import 'package:luma/src/desk/state.dart';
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
    if (uri.path.endsWith('/view')) return {'code': -509};
    final data = super.sample(uri);
    if (uri.path.endsWith('/articles')) {
      final records = ((data as Map)['data'] as Map)['articles'] as List;
      (records.last as Map)['summary'] = '更新时间：2026年12月23日 23:00（北京时间）\n专栏示例摘要';
    }
    return data;
  }
}

void main() {
  testWidgets('首页按七个入口排列，修改组件、调整顺序和宽度后保存，取消不覆盖布局', (tester) async {
    final prefs = MemoryPreferences();
    final desk = await openAtlas(tester, preferences: prefs);
    expect(Section.values.take(7).map((s) => s.nameZh), [
      '首页',
      '我的',
      '搜索',
      '数据',
      '图鉴',
      '出装',
      '更新',
    ]);
    expect(desk.section, Section.home);
    await _tap(tester, find.byKey(const Key('edit-home')));
    await _tap(tester, find.byTooltip('移除个人概览'));
    await _tap(tester, find.byTooltip('上移英雄胜率'));
    await _tap(tester, find.byTooltip('英雄胜率占满一行'));
    await _tap(tester, find.byKey(const ValueKey('add-quickSearch')));
    await _tap(tester, find.text('保存布局'));
    final layout = (await LocalLibrary(prefs).load()).dashboard;
    expect(layout.blocks.first, HomeBlock.leaders);
    expect(layout.blocks.last, HomeBlock.quickSearch);
    expect(layout.wide, {HomeBlock.leaders});
    expect(find.byKey(const Key('home-profile')), findsNothing);
    await _tap(tester, find.byKey(const Key('edit-home')));
    await _tap(tester, find.text('恢复默认'));
    await _tap(tester, find.text('取消'));
    expect(desk.library.dashboard.blocks, layout.blocks);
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

  testWidgets('可分批补齐中文历史正文，暂停后切换页面不会继续请求', (tester) async {
    final sample = SampleFeeds();
    final desk = await openAtlas(tester, sample: sample);
    desk.select(Section.updates);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('中文专栏'));
    expect(desk.updates.pending, 8);
    await _tap(tester, find.text('保存历史正文'));
    expect(desk.updates.pending, 7);
    await _tap(tester, find.text('暂停保存'));
    await tester.pump(const Duration(seconds: 7));
    expect(desk.updates.pending, 7);
    await _tap(tester, find.text('冬日活动开放'));
    expect(sample.paths.where((s) => s.endsWith('/view')), hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('中文正文限频时保留完整官方日志，可对照对应的中文摘要且不会重复请求', (tester) async {
    final source = _PartialNews();
    final desk = await openAtlas(tester, sample: source);
    desk.select(Section.updates);
    await tester.pumpAndSettle();
    expect(find.textContaining('Sample patch'), findsWidgets);
    await _tap(tester, find.text('查看中文摘要'));
    expect(find.textContaining('专栏示例摘要'), findsWidgets);
    expect(find.textContaining('显示摘要'), findsOneWidget);
    expect(find.text('已保存在本机'), findsNothing);
    await _tap(tester, find.text('对照英文'));
    expect(find.textContaining('Sample patch'), findsWidgets);
    expect(source.paths.where((s) => s.endsWith('/view')), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('宽窗切换中文和官方，窄窗从更多页面打开一条更新', (tester) async {
    final sample = SampleFeeds();
    final desk = await openAtlas(tester, sample: sample);
    desk.select(Section.updates);
    await tester.pumpAndSettle();
    expect(find.textContaining('预览内容'), findsWidgets);
    expect(find.text('Game Update'), findsOneWidget);
    await _tap(tester, find.text('对照英文'));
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
    await _tap(tester, find.text('中文专栏'));
    await _tap(tester, find.text('节日商店与平衡性调整'));
    expect(find.text('更新详情'), findsOneWidget);
    for (final endpoint in [
      '/v2/patches',
      '/x/article/list/web/articles',
      '/x/article/view',
    ]) {
      expect(sample.paths.where((p) => p == endpoint), hasLength(1));
    }
    expect(tester.takeException(), isNull);
  });
}
