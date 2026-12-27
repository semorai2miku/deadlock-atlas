import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/app/windows_desktop.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/atlas_storage/wiki_archive.dart';
import 'package:luma/src/desk/field/board.dart';
import 'package:luma/src/desk/field/markers.dart';
import 'package:luma/src/desk/field/overlays.dart';
import 'package:luma/src/desk/field/projection.dart';
import 'package:luma/src/desk/field/terrain.dart';
import 'package:luma/src/desk/home_page.dart';
import 'package:luma/src/desk/report_page.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';
import '../support/field_data.dart';
import '../support/gallery_host.dart';
import '../support/wiki_data.dart';

void main() {
  final wiki = WikiArchive.open('assets/wiki/atlas.sqlite')!;
  tearDownAll(wiki.close);
  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Future<void> tap(WidgetTester tester, String id) async {
    final button = key(id);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await settle(tester);
  }

  Future<SampleFeeds> open(
    WidgetTester tester, {
    bool report = false,
    bool english = false,
    bool clipboard = false,
  }) async {
    final docs = MemoryDocuments();
    final feeds = SampleFeeds();
    seedGuide(docs, wiki);
    seedReplay(docs, id: 12345);
    final desk = await openAtlas(
      tester,
      documents: docs,
      copyImage: clipboard ? WindowsDesktop.copyImage : null,
      sample: feeds,
      wiki: wiki,
      appearance: TestAppearanceRepository(
        value: Appearance(language: english ? AppLanguage.en : AppLanguage.zh),
      ),
      size: const Size(1380, 960),
    );
    if (report) {
      openReport(tester.element(find.byType(HomePage)), 12345, account: 42);
      await settle(tester);
    } else {
      await tester.runAsync(() => desk.api.items().open().last);
      desk.select(Section.catalog);
      await settle(tester);
      await tap(tester, 'wiki-map');
    }
    return feeds;
  }

  FieldBoard board(WidgetTester tester) =>
      tester.widget<FieldBoard>(find.byType(FieldBoard));
  FieldLens lens(WidgetTester tester) =>
      (tester
                  .widget<CustomPaint>(
                    find.byWidgetPredicate(
                      (w) => w is CustomPaint && w.painter is TerrainPainter,
                    ),
                  )
                  .painter!
              as TerrainPainter)
          .lens;

  testWidgets('选点、层开关、计时、缩放和翻转使用同一坐标，切换到图文会暂停', (tester) async {
    await open(tester);
    expect(board(tester).selected?.kind, SiteKind.boss);
    await tap(tester, 'field-clear-site');
    expect(find.text('等待刷新'), findsOneWidget);
    await tap(tester, 'field-undo-site');
    await tap(tester, 'time-weak');
    expect(board(tester).second, 120);
    await tap(tester, 'layer-camps');
    expect(board(tester).selected, isNull);
    await tap(tester, 'layer-camps');
    final p = tester.getCenter(key('field-surface'));
    await tester.sendEventToBinding(
      PointerScrollEvent(
        device: 13,
        kind: PointerDeviceKind.mouse,
        position: p,
        scrollDelta: const Offset(0, -240),
      ),
    );
    await tester.pumpAndSettle();
    expect(lens(tester).zoom, greaterThan(1));
    await tester.tap(find.byTooltip('切换阵营视角'));
    await tester.pumpAndSettle();
    final camera = lens(tester);
    expect(camera.flipped, isTrue);
    final bridge = board(tester).sites
        .firstWhere((s) => s.kind == SiteKind.bridge);
    await tester.tapAt(
      tester.getTopLeft(key('field-surface')) + camera.pixel(bridge.position),
    );
    await tester.pumpAndSettle();
    expect(board(tester).selected, bridge);
    await tester.tap(key('field-play'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    final before = board(tester).second;
    expect(before, 150);
    await tester.tap(key('field-guide'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 50));
    await tap(tester, 'field-resources');
    expect(board(tester).second, inInclusiveRange(before, before + 2));
    expect(find.byTooltip('播放'), findsOneWidget);
  });

  testWidgets('关键点按时间前后跳转，暂停时保留倍速并能定位手动计时的营地', (tester) async {
    await open(tester);
    await tap(tester, 'field-reset-clock');
    expect(
      tester.widget<IconButton>(key('field-previous-moment')).onPressed,
      isNull,
    );
    await tap(tester, 'field-next-moment');
    expect(board(tester).second, 120);
    final camp = board(tester).selected!;
    expect(camp.kind, SiteKind.weak);
    await tap(tester, 'field-clear-site');
    await tap(tester, 'field-speed');
    await tap(tester, 'field-next-moment');
    expect(board(tester).second, 180);
    await tap(tester, 'field-next-moment');
    expect(board(tester).second, 205);
    expect(board(tester).selected, same(camp));
    await tap(tester, 'field-previous-moment');
    expect(board(tester).second, 180);
    await tester.tap(key('field-play'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(board(tester).second, 210);
    await tester.tap(key('field-next-moment'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(board(tester).second, 300);
    expect(find.text('30×'), findsOneWidget);
    expect(find.byTooltip('播放'), findsOneWidget);
    tester.view.physicalSize = const Size(340, 540);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tap(tester, 'field-previous-moment');
    expect(board(tester).second, 205);
    expect(tester.takeException(), isNull);
  });

  testWidgets('复制战术地图仅截取当前视口，标记会出现在图片中', (tester) async {
    const host = MethodChannel('dev.semorai.luma/desktop');
    final messenger = tester.binding.defaultBinaryMessenger;
    List<Object?>? payload;
    var accepts = true;
    messenger.setMockMethodCallHandler(host, (call) async {
      if (call.method != 'copyImage') return null;
      payload = call.arguments as List<Object?>;
      return accepts;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(host, null));
    await open(tester, clipboard: true);
    expect(find.byTooltip('复制地图'), findsNothing);
    await tap(tester, 'field-plan');
    final copy = find.byWidgetPredicate(
      (w) => w is IconButton && w.tooltip == '复制地图',
    );
    final size = tester.getSize(key('field-surface'));
    final width = size.width.ceil(), height = size.height.ceil();
    Future<Uint8List> capture() async {
      payload = null;
      final button = tester.widget<IconButton>(copy);
      await tester.runAsync(() async {
        await (button.onPressed! as Future<void> Function())();
      });
      await tester.pumpAndSettle();
      expect(payload!.take(2), [width, height]);
      final data = payload![2] as Uint8List;
      expect(data.length, width * height * 4);
      return data;
    }

    final before = await capture();
    expect(find.text('地图已复制'), findsOneWidget);
    await tap(tester, 'plan-mark');
    await tester.tapAt(tester.getCenter(key('field-surface')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    final after = await capture();
    var changed = 0;
    for (var i = 0; i < before.length; i += 4) {
      if (before[i] != after[i]) {
        changed++;
        final x = (i ~/ 4) % width, y = (i ~/ 4) ~/ width;
        expect((x - width / 2).abs(), lessThan(50));
        expect((y - height / 2).abs(), lessThan(50));
      }
    }
    expect(changed, greaterThan(10));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    accepts = false;
    await capture();
    expect(find.text('无法访问剪贴板'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('绘制曲线时保留资源与已完成路线图层，取消指针不残留草稿', (tester) async {
    await open(tester);
    await tap(tester, 'field-plan');
    await tap(tester, 'plan-route');
    final plan = board(tester).plan!;
    final center = tester.getCenter(key('field-surface'));
    final gesture = await tester.startGesture(
      center - const Offset(135, 30),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(60, 50));
    await tester.pump();
    Widget layer(bool sites) => tester.widget<CustomPaint>(
      find.byWidgetPredicate(
        (w) =>
            w is CustomPaint &&
            (sites
                ? w.painter is SitePainter
                : w.painter is PlanPainter &&
                      !(w.painter! as PlanPainter).activeLayer),
      ),
    );
    final fixed = layer(false);
    final sites = layer(true);
    for (var i = 0; i < 12; i++) {
      await gesture.moveBy(Offset(8, i < 6 ? -7 : 8));
      await tester.pump(const Duration(milliseconds: 8));
    }
    expect(plan.sketch.length, greaterThan(8));
    expect(layer(false), same(fixed));
    expect(layer(true), same(sites));
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(plan.sketch, isEmpty);
    expect(plan.current.lines, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('步骤与地图双向选择，退出工具后可以拖动整条路线和分别删除', (tester) async {
    await open(tester);
    await tap(tester, 'field-plan');
    final plan = board(tester).plan!;
    final center = tester.getCenter(key('field-surface'));
    expect(plan.tool, isNull);
    expect(key('plan-vision'), findsNothing);
    expect(key('plan-pan'), findsNothing);
    await tap(tester, 'plan-mark');
    await tester.tapAt(center + const Offset(125, 105));
    await tester.pumpAndSettle();
    await tap(tester, 'plan-position');
    await tester.tapAt(center + const Offset(0, 190));
    await tester.pumpAndSettle();
    await tap(tester, 'plan-route');
    for (final dy in [-100.0, 0.0]) {
      await tester.dragFrom(
        center + Offset(-100, dy),
        const Offset(200, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
    }
    expect(plan.current.steps.map((s) => s.id), [1, 2, 3, 4]);
    await tap(tester, 'plan-route');
    expect(plan.tool, isNull);
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(plan.selected, 4);
    await tap(tester, 'plan-step-3');
    expect(plan.selected, 3);
    final before = plan.current.lines.first;
    final other = plan.current.lines.last;
    await tester.dragFrom(
      center + const Offset(0, -100),
      const Offset(0, 55),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    final moved = plan.current.lines.first;
    expect(plan.selected, 3);
    expect(
      lens(tester).pixel(moved.points.first).dy -
          lens(tester).pixel(before.points.first).dy,
      closeTo(55, 1),
    );
    expect(plan.current.lines.last, same(other));
    expect(plan.current.steps.map((s) => s.id), [1, 2, 3, 4]);
    await tap(tester, 'remove-plan-3');
    expect(plan.current.lines.single, same(other));
    await tap(tester, 'remove-plan-1');
    expect(plan.current.pins, isEmpty);
    await tap(tester, 'remove-plan-2');
    expect(plan.current.heroes, isEmpty);
    await tap(tester, 'field-undo');
    expect(plan.current.heroes, hasLength(1));
    await tester.tapAt(center + const Offset(160, -140));
    await tester.pumpAndSettle();
    expect(plan.current.steps.length, 2);
    expect(plan.selected, isNull);
  });

  testWidgets('拖动英雄不平移，路线、标记与撤销保留到切栏后', (tester) async {
    await open(tester);
    await tap(tester, 'field-plan');
    final origin = tester.getCenter(key('field-surface'));
    await tap(tester, 'plan-position');
    final pos = origin + const Offset(-80, 65);
    await tester.tapAt(pos);
    await tester.pumpAndSettle();
    final plan = board(tester).plan!;
    final start = plan.current.heroes.single;
    await tester.dragFrom(
      pos,
      const Offset(140, 30),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(
      plan.current.heroes.single.point.x,
      greaterThan(start.point.x + 2000),
    );
    expect(lens(tester).pan, Offset.zero);
    await tap(tester, 'plan-route');
    await tester.timedDragFrom(
      origin,
      const Offset(-160, -80),
      const Duration(milliseconds: 360),
    );
    await tester.pumpAndSettle();
    expect(plan.current.lines.single.points.length, greaterThanOrEqualTo(2));
    await tap(tester, 'plan-mark');
    await tester.tapAt(pos);
    await tester.pumpAndSettle();
    expect(plan.current.pins, hasLength(1));
    await tap(tester, 'field-undo');
    expect(plan.current.pins, isEmpty);
    await tap(tester, 'field-guide');
    await tap(tester, 'field-plan');
    expect(board(tester).plan!.current.lines, hasLength(1));
    await tap(tester, 'field-reset-plan');
    expect(plan.current.empty, isTrue);
    await tap(tester, 'field-undo');
    expect(plan.current.heroes, hasLength(1));
  });

  testWidgets('从地图按比赛号重放，无需加载玩家账户，切换英文字段和窄屏不遮挡滑块', (tester) async {
    final feeds = await open(tester, english: true);
    await tap(tester, 'field-replay');
    expect(
      find.text('Enter a match ID to view recorded paths'),
      findsOneWidget,
    );
    await tester.enterText(key('field-match'), '12345');
    await tap(tester, 'field-find');
    expect(board(tester).replay!.tracks, hasLength(12));
    await tap(tester, 'next-death');
    expect(board(tester).second, 85);
    expect(find.text('Dead'), findsOneWidget);
    expect(key('track-1'), findsNothing);
    await tap(tester, 'next-death');
    expect(board(tester).second, 135);
    await tap(tester, 'previous-death');
    expect(board(tester).second, 85);
    await tap(tester, 'pick-track-5');
    expect(board(tester).slot, 5);
    expect(feeds.paths, isNot(contains('/v1/matches/12345/metadata')));
    tester.view.physicalSize = const Size(760, 580);
    await settle(tester);
    expect(key('field-slider').hitTestable(), findsOneWidget);
    tester.view.physicalSize = const Size(340, 440);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await settle(tester);
    await tester.ensureVisible(key('field-slider'));
    await settle(tester);
    for (final id in ['field-resources', 'field-plan', 'field-guide']) {
      await tap(tester, id);
    }
  });

  testWidgets('对局详情仅选地图时加载回放，装备页与地图共享进度', (tester) async {
    final feeds = await open(tester, report: true);
    expect(feeds.paths, isNot(contains('/v1/matches/12345/metadata')));
    await tester.tap(find.text('地图回放'));
    await settle(tester);
    await tap(tester, 'next-death');
    await tester.tap(find.text('装备与技能'));
    await settle(tester);
    expect(tester.widget<Slider>(key('loadout-slider')).value, 85);
    await tester.tap(find.text('地图回放'));
    await settle(tester);
    expect(board(tester).second, 85);
  });
}
