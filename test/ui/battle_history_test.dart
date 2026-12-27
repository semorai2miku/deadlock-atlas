import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/desk/battle_filters.dart';
import 'package:luma/src/desk/profile.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';

Future<AtlasState> openHistory(
  WidgetTester tester, {
  required SampleFeeds sample,
  Size size = const Size(1180, 800),
}) async {
  final prefs = MemoryPreferences();
  await LocalLibrary(prefs).save(const Library(linkedAccount: 42));
  final desk = await openAtlas(
    tester,
    preferences: prefs,
    sample: sample,
    size: size,
  );
  desk.select(Section.profile);
  await settleStats(tester);
  return desk;
}

Future<void> settleStats(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 130));
  await tester.pumpAndSettle();
}

Future<void> choose(WidgetTester tester, String id, String label) async {
  await tester.tap(find.byKey(Key('filter-$id')));
  await tester.pumpAndSettle();
  final option = find.descendant(
    of: find.byKey(const Key('luma-options')),
    matching: find.text(label),
  );
  await tester.tap(option.hitTestable().first);
  await settleStats(tester);
}

class _UnavailableHistory extends SampleFeeds {
  _UnavailableHistory(this.failure);
  final ResourceFailure failure;

  @override
  Future<DocumentResponse> fetch(PublicResource resource, {String? etag}) {
    if (resource.uri.path.endsWith('/match-history')) {
      return Future.error(failure);
    }
    return super.fetch(resource, etag: etag);
  }
}

void main() {
  testWidgets('已关联但无公开对局时保留账号，不展示段位和虚假统计，刷新后显示第一场', (tester) async {
    final sample = SampleFeeds()..games = 0;
    final desk = await openHistory(tester, sample: sample);
    expect(find.text('测试玩家'), findsOneWidget);
    expect(find.text('暂无公开战绩'), findsOneWidget);
    expect(find.byType(BattlePager), findsNothing);
    expect(find.text('KDA'), findsNothing);
    expect(find.text('0%'), findsNothing);
    expect(sample.paths.where((p) => p.endsWith('/rank')), isEmpty);
    await tester.tap(find.text('更换账号'));
    await settleStats(tester);
    expect(find.text('更换关联账号'), findsOneWidget);
    Navigator.pop(tester.element(find.byType(AlertDialog)));
    await settleStats(tester);
    expect(desk.library.linkedAccount, 42);
    sample.games = 1;
    await tester.tap(find.text('刷新战绩'));
    await settleStats(tester);
    expect(find.byKey(const Key('match-100000')), findsOneWidget);
    expect(find.text('暂无公开战绩'), findsNothing);
    expect(sample.paths.where((p) => p.endsWith('/rank')), hasLength(1));
  });

  testWidgets('首页区分账号和近期记录，查看他人空战绩不提供切换本人账号', (tester) async {
    final sample = SampleFeeds()..games = 0;
    final desk = await openAtlas(tester, sample: sample);
    await desk.change((library) => library.link(42));
    await settleStats(tester);
    expect(find.text('暂无公开战绩'), findsOneWidget);
    expect(find.text('暂无近期对局'), findsOneWidget);
    expect(find.text('段位暂不可用'), findsNothing);
    desk.viewPlayer(77);
    await settleStats(tester);
    expect(find.text('好友代码  77'), findsOneWidget);
    expect(find.text('暂无公开战绩'), findsOneWidget);
    expect(find.text('更换账号'), findsNothing);
    expect(desk.library.linkedAccount, 42);
    expect(desk.library.recent, isEmpty);
  });

  for (final (failure, message) in const [
    (ResourceFailure(FailureKind.offline), '无法连接数据服务，请检查网络'),
    (ResourceFailure(FailureKind.restricted, status: 403), '当前资料无法公开访问'),
  ]) {
    testWidgets('没有战绩的界面与 $message 分开处理', (tester) async {
      await openHistory(tester, sample: _UnavailableHistory(failure));
      expect(find.text(message), findsOneWidget);
      expect(find.text('暂无公开战绩'), findsNothing);
      expect(find.text('好友代码  42'), findsOneWidget);
    });
  }

  testWidgets('Windows 默认大小和常见缩放下首屏可见 10 条与分页', (tester) async {
    final history = find.byKey(const Key('history-scroll'));
    final sample = SampleFeeds()..games = 155;
    await openHistory(tester, sample: sample, size: const Size(1315, 892));
    for (final size in const [
      Size(1315, 892),
      Size(1180, 800),
      Size(1280, 754),
      Size(1150, 680),
    ]) {
      tester.view.physicalSize = size;
      await settleStats(tester);
      final area = tester.getRect(history);
      final last = tester.getRect(find.byKey(const Key('match-100145')));
      final pager = tester.getRect(find.byType(BattlePager));
      expect(last.bottom, lessThanOrEqualTo(area.bottom), reason: '$size');
      expect(pager.top, greaterThanOrEqualTo(last.bottom), reason: '$size');
      expect(pager.bottom, lessThanOrEqualTo(size.height), reason: '$size');
      expect(
        tester
            .widget<CustomScrollView>(history)
            .controller!
            .position
            .maxScrollExtent,
        0,
        reason: '$size',
      );
    }
    expect(sample.battleDetails, hasLength(1));
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant(<TargetPlatform>{TargetPlatform.windows}));

  testWidgets('个人页和临时战绩的滚动条覆盖原有边缘，不挤压表格或遮住时间列', (tester) async {
    final sample = SampleFeeds()..games = 55;
    await openHistory(tester, sample: sample, size: const Size(1340, 800));
    final viewport = find.byKey(const Key('history-scroll'));
    final bar = find.byKey(const Key('history-scrollbar'));
    Future<void> check() async {
      final box = tester.getRect(viewport);
      final track = tester.getRect(bar);
      expect(track, box);
      final theme = ScrollbarTheme.of(tester.element(bar));
      for (final states in [
        <WidgetState>{},
        {WidgetState.hovered},
        {WidgetState.dragged},
      ]) {
        final width = theme.thickness!.resolve(states)!;
        expect(width + theme.crossAxisMargin!, lessThan(14));
      }
      expect(
        find.descendant(of: viewport, matching: find.byType(Scrollbar)),
        findsNothing,
      );
      final scroll = tester.widget<CustomScrollView>(viewport).controller!;
      expect(tester.widget<Scrollbar>(bar).controller, same(scroll));
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await settleStats(tester);
      final last = tester.getRect(find.byKey(const Key('match-100045')));
      expect(last.right, box.right);
      expect(tester.getRect(viewport), box);
      expect(
        last.bottom,
        lessThan(tester.getTopLeft(find.byType(BattlePager)).dy),
      );
      expect(last.bottom, lessThanOrEqualTo(box.bottom));
      expect(tester.takeException(), isNull);
    }

    await check();
    openPlayerHistory(tester.element(viewport), 43);
    await settleStats(tester);
    await check();
  });

  testWidgets('Windows 使用鼠标悬停、拖动和松开右侧滑块时，战绩表和分页位置保持不变', (tester) async {
    await openHistory(
      tester,
      sample: SampleFeeds()..games = 155,
      size: const Size(1250, 805),
    );
    await tester.tap(find.byKey(const Key('filter-size')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('luma-options')),
        matching: find.text('50 场 / 页'),
      ),
    );
    await settleStats(tester);
    final viewport = find.byKey(const Key('history-scroll'));
    final scroll = tester.widget<CustomScrollView>(viewport).controller!;
    final view = tester.getRect(viewport);
    final controls = find.byKey(const Key('floating-pager'));
    final pager = tester.getRect(controls);
    expect(scroll.position.maxScrollExtent, greaterThan(view.height));
    scroll.jumpTo(1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final thumb = view.topRight + const Offset(-3, 45);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    await mouse.moveTo(thumb);
    await tester.pumpAndSettle();
    expect(tester.getRect(viewport), view);
    await mouse.down(thumb);
    await mouse.moveBy(const Offset(0, 28));
    await tester.pump();
    await mouse.moveBy(const Offset(0, 125));
    await tester.pump();
    expect(scroll.offset, greaterThan(60));
    expect(tester.getRect(viewport), view);
    expect(tester.getRect(controls), pager);
    await mouse.up();
    await mouse.moveTo(view.center);
    await tester.pumpAndSettle();
    expect(tester.getRect(viewport), view);
    expect(tester.getRect(controls), pager);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('小窗口只查基础信息，放宽后才加载战斗数据', (tester) async {
    final sample = SampleFeeds();
    await openHistory(tester, sample: sample, size: const Size(520, 660));
    expect(sample.battleDetails, isEmpty);
    tester.view.physicalSize = const Size(1220, 760);
    await settleStats(tester);
    expect(sample.battleDetails, hasLength(1));
    expect(find.text('目标伤害'), findsOneWidget);
  });

  testWidgets('附加列请求离线时仍可翻页，重新连接后重试补齐', (tester) async {
    final sample = SampleFeeds();
    await openHistory(tester, sample: sample);
    sample.offline = true;
    await tester.tap(find.byTooltip('下一页'));
    await settleStats(tester);
    expect(find.textContaining('部分战斗数据未更新'), findsOneWidget);
    expect(find.byKey(const Key('match-100014')), findsOneWidget);
    sample.offline = false;
    await tester.tap(find.text('重试').hitTestable().first);
    await settleStats(tester);
    expect(find.textContaining('部分战斗数据未更新'), findsNothing);
    expect(find.byKey(const Key('match-100014')), findsOneWidget);
  });

  testWidgets('整体概览保持不变，翻页每次只查缺失字段，返回复用已读页', (tester) async {
    final sample = SampleFeeds();
    final desk = await openHistory(tester, sample: sample);
    int detailCalls() => sample.battleDetails.length;
    expect(find.text('整体胜率'), findsOneWidget);
    expect(find.text('60%'), findsOneWidget);
    expect(find.text('幽虚影 II'), findsOneWidget);
    expect(find.text('超过 96% 的玩家'), findsOneWidget);
    expect(find.byKey(const Key('match-100024')), findsOneWidget);
    expect(find.text('15.2k'), findsWidgets);
    expect(detailCalls(), 1);
    await tester.tap(find.byTooltip('下一页'));
    await settleStats(tester);
    expect(find.byKey(const Key('match-100014')), findsOneWidget);
    expect(find.byKey(const Key('match-100024')), findsNothing);
    expect(detailCalls(), 2);
    await tester.tap(find.byKey(const Key('page-3')));
    await settleStats(tester);
    expect(find.byKey(const Key('match-100004')), findsOneWidget);
    expect(find.byKey(const Key('match-100000')), findsOneWidget);
    expect(detailCalls(), 3);
    await tester.tap(find.byTooltip('上一页'));
    await settleStats(tester);
    desk.select(Section.settings);
    await tester.pumpAndSettle();
    desk.select(Section.profile);
    await settleStats(tester);
    expect(find.byKey(const Key('match-100014')), findsOneWidget);
    expect(detailCalls(), 3);
    await choose(tester, 'size', '20 场 / 页');
    expect(find.byKey(const Key('match-100024')), findsOneWidget);
    expect(detailCalls(), 3);
    expect(find.text('60%'), findsOneWidget);
    expect(
      sample.paths.where((s) => s.endsWith('/match-history')),
      hasLength(1),
    );
  });

  testWidgets('直接跳转到省略页，回车与按钮共用范围限制，筛选后复位', (tester) async {
    final sample = SampleFeeds()..games = 165;
    await openHistory(tester, sample: sample);
    final input = find.byKey(const Key('page-input'));
    String number() => tester.widget<TextField>(input).controller!.text;
    expect(number(), '1');
    expect(find.byKey(const Key('page-12')), findsNothing);
    await tester.enterText(input, '12');
    await settleStats(tester);
    expect(sample.battleDetails, hasLength(1));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settleStats(tester);
    expect(find.byKey(const Key('match-100054')), findsOneWidget);
    expect(number(), '12');
    await tester.enterText(input, '999');
    await tester.tap(find.byKey(const Key('page-go')));
    await settleStats(tester);
    expect(number(), '17');
    expect(find.byKey(const Key('match-100004')), findsOneWidget);
    await tester.tap(find.byTooltip('上一页'));
    await settleStats(tester);
    expect(number(), '16');
    await choose(tester, 'mode', '匹配');
    expect(number(), '1');
    await tester.enterText(input, '0');
    await tester.tap(find.byKey(const Key('page-go')));
    await settleStats(tester);
    expect(number(), '1');
  });

  testWidgets('窄窗口可以直接跳页，放大字号和切换宽度后仍能定位当前页', (tester) async {
    final sample = SampleFeeds()..games = 165;
    await openHistory(tester, sample: sample, size: const Size(340, 490));
    final input = find.byKey(const Key('page-input'));
    final go = find.byKey(const Key('page-go'));
    String currentPage() => tester.widget<TextField>(input).controller!.text;
    expect(find.byKey(const Key('page-1')), findsNothing);
    expect(go.hitTestable(), findsOneWidget);
    await tester.enterText(input, '12');
    await tester.tap(go);
    await settleStats(tester);
    expect(currentPage(), '12');
    await tester.enterText(input, '');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settleStats(tester);
    expect(currentPage(), '12');
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final (width, scale) in [(520.0, 1.0), (850.0, 1.5), (1450.0, 1.4)]) {
      tester.view.physicalSize = Size(width, 780);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await settleStats(tester);
      expect(go.hitTestable(), findsOneWidget);
      expect(currentPage(), '12');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('四位页码在各布局的最小宽度下都能跳转', (tester) async {
    final history = MatchHistory([
      for (var id = 1; id <= 11005; id++)
        PlayedGame(
          id: id,
          time: DateTime.utc(2026),
          hero: 1,
          outcome: Outcome.win,
        ),
    ]);
    final page = BattleLog(history).page(1099);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1180, 720);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final width in [290.0, 428.0, 576.0, 946.0]) {
      int? target;
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.build(),
          home: Scaffold(
            body: SizedBox(
              width: width,
              child: BattlePager(
                page: page,
                onPage: (n) => target = n,
                onSize: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final input = find.byKey(const Key('page-input'));
      await tester.enterText(input, '1100');
      await tester.tap(find.byKey(const Key('page-go')));
      await tester.pumpAndSettle();
      expect(target, 1100);
      expect(tester.takeException(), isNull, reason: '宽度 $width');
    }
  });

  testWidgets('按模式与英雄筛选时，胜率、KDA 和走势一起切换，翻页保持样本', (tester) async {
    final sample = SampleFeeds();
    await openHistory(tester, sample: sample);
    await tester.tap(find.byTooltip('下一页'));
    await settleStats(tester);
    await choose(tester, 'mode', '匹配');
    expect(find.textContaining('筛选结果'), findsNothing);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('5.15'), findsOneWidget);
    expect(find.textContaining('近 5 场胜率  100%'), findsOneWidget);
    await choose(tester, 'mode', '乱斗');
    expect(find.text('0%'), findsOneWidget);
    expect(find.text('6.00'), findsOneWidget);
    await choose(tester, 'mode', '天梯');
    expect(find.text('共 15 场'), findsOneWidget);
    expect(find.text('66.7%'), findsOneWidget);
    expect(find.text('5.20'), findsOneWidget);
    expect(find.byKey(const Key('match-100024')), findsOneWidget);
    await tester.tap(find.byTooltip('下一页'));
    await settleStats(tester);
    expect(find.text('5.20'), findsOneWidget);
    await tester.tap(find.byKey(const Key('filter-hero')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('filter-hero-search')),
      'chiyan',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('hero-option-1')));
    await settleStats(tester);
    expect(find.text('共 3 场'), findsOneWidget);
    expect(find.text('3.13'), findsOneWidget);
    expect(find.byKey(const Key('filter-outcome')), findsNothing);
    expect(find.text('66.7%'), findsOneWidget);
    await tester.tap(find.byKey(const Key('filter-mode')));
    await tester.pumpAndSettle();
    expect(find.text('人机'), findsNothing);
    await tester.tap(find.text('乱斗').hitTestable().first);
    await settleStats(tester);
    expect(find.text('没有符合条件的对局'), findsOneWidget);
    expect(find.text('3.13'), findsNothing);
    await tester.tap(find.text('清空筛选'));
    await settleStats(tester);
    expect(find.text('共 25 场'), findsOneWidget);
    expect(find.text('60%'), findsOneWidget);
    expect(find.text('5.38'), findsOneWidget);
    expect(find.byKey(const Key('match-100024')), findsOneWidget);
  });

  testWidgets('连续翻页只加载停留页，侧栏收展和大历史滚动不重查账号', (tester) async {
    final sample = SampleFeeds()..games = 165;
    await openHistory(tester, sample: sample);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip('下一页'));
      await tester.pump(const Duration(milliseconds: 18));
    }
    await settleStats(tester);
    expect(sample.battleDetails, hasLength(2));
    expect(find.byKey(const Key('match-100134')), findsOneWidget);
    await choose(tester, 'size', '50 场 / 页');
    final count = sample.paths.length;
    await tester.drag(
      find.byKey(const Key('history-scroll')),
      const Offset(0, -650),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sidebar-toggle')));
    await tester.pump(const Duration(milliseconds: 78));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sidebar-toggle')));
    await tester.pumpAndSettle();
    expect(sample.paths, hasLength(count));
    expect(tester.takeException(), isNull);
  });
}
