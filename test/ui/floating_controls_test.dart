import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/atlas/dashboard.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';
import '../support/gallery_host.dart';

Finder _key(String value) => find.byKey(ValueKey(value));

Future<AtlasState> _phone(WidgetTester tester) async {
  tester.view.systemGestureInsets = const FakeViewPadding(bottom: 42);
  addTearDown(tester.view.resetSystemGestureInsets);
  final preferences = MemoryPreferences();
  await LocalLibrary(preferences).save(const Library(linkedAccount: 42));
  return openAtlas(
    tester,
    preferences: preferences,
    supportsSteam: false,
    sample: SampleFeeds()..rankedPlayers = 210,
    size: const Size(360, 760),
  );
}

void main() {
  final android = TargetPlatformVariant.only(TargetPlatform.android);
  testWidgets('Android 编辑时滑动卡片正文只滚动，手柄排序后保存，桌面宽度选项不可见', (tester) async {
    final state = await _phone(tester);
    final saved = state.library.dashboard;
    await tester.tap(_key('edit-home'));
    await tester.pumpAndSettle();
    final scroll = tester
        .widget<ReorderableList>(_key('dashboard-scroll'))
        .controller!;
    final first = _key('enabled-profile');
    final next = _key('enabled-recent');
    expect(find.byTooltip('改为并排'), findsNothing);
    expect(find.byTooltip('占满一行'), findsNothing);
    await tester.drag(first, const Offset(0, -245));
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(100));
    expect(
      tester.getTopLeft(next).dy,
      greaterThan(tester.getTopLeft(first).dy),
    );
    await tester.dragFrom(const Offset(95, 235), const Offset(0, 420));
    await tester.pumpAndSettle();
    expect(scroll.offset, 0);
    final from = tester.getCenter(_key('drag-recent'));
    final target = tester.getCenter(_key('drag-profile'));
    await tester.timedDragFrom(
      from,
      target - from,
      const Duration(milliseconds: 520),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(next).dy, lessThan(tester.getTopLeft(first).dy));
    expect(state.library.dashboard, same(saved));
    final beforeSave = scroll.offset;
    await tester.tap(_key('save-home'));
    await tester.pumpAndSettle();
    expect(state.library.dashboard.blocks.take(2), [
      HomeBlock.recent,
      HomeBlock.profile,
    ]);
    expect(state.library.dashboard.wide, saved.wide);
    expect(scroll.offset, beforeSave);
    expect(tester.takeException(), isNull);
  }, variant: android);

  testWidgets('英文长标题在编辑时为拖动手柄留出空间', (tester) async {
    await openAtlas(
      tester,
      size: const Size(360, 760),
      supportsSteam: false,
      appearance: TestAppearanceRepository(
        value: const Appearance(language: AppLanguage.en),
      ),
    );
    await tester.tap(_key('edit-home'));
    await tester.pumpAndSettle();
    final title = find
        .descendant(
          of: _key('enabled-leaders'),
          matching: find.textContaining('Hero win rates'),
        )
        .first;
    expect(
      tester.getTopRight(title).dx,
      lessThan(tester.getTopLeft(_key('drag-leaders')).dx),
    );
    expect(tester.takeException(), isNull);
  }, variant: android);

  testWidgets('Android 编辑时新增的末张卡片在底栏上方，返回顶部不改变排序，平板仍为单列', (tester) async {
    final state = await _phone(tester);
    await tester.tap(_key('edit-home'));
    await tester.pumpAndSettle();
    for (final name in ['favoriteHeroes', 'quickSearch', 'publicMatches']) {
      await tester.tap(_key('add-home'));
      await tester.pumpAndSettle();
      await tester.tap(_key('add-$name'));
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(_key('enabled-$name')).dy,
        lessThan(tester.getTopLeft(_key('bottom-navigation')).dy),
      );
    }
    final scroll = tester
        .widget<ReorderableList>(_key('dashboard-scroll'))
        .controller!;
    for (var i = 0; i < 12 && scroll.offset > 0; i++) {
      final prev = scroll.offset;
      await tester.dragFrom(const Offset(75, 185), const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(scroll.offset, lessThan(prev));
    }
    expect(scroll.offset, 0);
    tester.view.physicalSize = const Size(1250, 920);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(_key('enabled-leaders')).dy,
      greaterThan(tester.getBottomLeft(_key('enabled-recent')).dy),
    );
    expect(find.byTooltip('占满一行'), findsNothing);
    await tester.tap(_key('save-home'));
    await tester.pumpAndSettle();
    expect(state.library.dashboard.blocks, HomeBlock.values);
    expect(tester.takeException(), isNull);
  }, variant: android);

  testWidgets('战绩和排行滚到浮层后面，分页两旁可滑动，末条完整可点', (tester) async {
    final state = await _phone(tester);
    for (final (section, listId, lastId) in [
      (Section.profile, 'history-scroll', 'match-100015'),
      (Section.leaderboard, 'ladder-list', 'ladder-player-141'),
    ]) {
      state.select(section);
      await tester.pumpAndSettle();
      final viewport = _key(listId);
      final bounds = tester.getRect(viewport);
      final pager = tester.getRect(_key('floating-pager'));
      final bar = tester.getRect(_key('bottom-navigation'));
      final scroll = tester.widget<CustomScrollView>(viewport).controller!;
      expect(bounds.bottom, greaterThan(bar.bottom));
      expect(pager.width, lessThan(bounds.width - 20));
      expect(pager.bottom, lessThan(bar.top - 5));
      expect(bar.bottom, lessThanOrEqualTo(760 - 42));
      await tester.dragFrom(
        Offset(bounds.left + 10, pager.center.dy),
        const Offset(0, -170),
      );
      await tester.pumpAndSettle();
      expect(scroll.offset, greaterThan(50));
      for (var i = 0; i < 4 && scroll.position.extentAfter > 0; i++) {
        scroll.jumpTo(scroll.position.maxScrollExtent);
        await tester.pumpAndSettle();
      }
      expect(_key(lastId).hitTestable(), findsOneWidget);
      expect(tester.getBottomLeft(_key(lastId)).dy, lessThan(pager.top));
      expect(tester.getRect(_key('floating-pager')), pager);
      await tester.tap(find.byTooltip('下一页'));
      await tester.pumpAndSettle();
      expect(scroll.offset, 0);
      expect(tester.takeException(), isNull);
    }
  }, variant: android);

  testWidgets('手机调出键盘后分页避开输入法，跳页后恢复悬浮位置', (tester) async {
    final desk = await _phone(tester);
    desk.select(Section.profile);
    await tester.pumpAndSettle();
    final pager = _key('floating-pager');
    final before = tester.getRect(pager);
    await tester.tap(_key('page-input'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(pager).dy, lessThanOrEqualTo(460));
    await tester.enterText(_key('page-input'), '3');
    await tester.tap(_key('page-go'));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(_key('match-100004').hitTestable(), findsOneWidget);
    expect(tester.getRect(pager), before);
    expect(tester.takeException(), isNull);
  }, variant: android);
}
