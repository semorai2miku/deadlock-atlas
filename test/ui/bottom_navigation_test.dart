import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/navigation.dart';
import 'package:luma/src/desk/state.dart' show AtlasState;
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';
import '../support/gallery_host.dart';

Finder key(String name) => find.byKey(Key(name));

Future<void> tap(WidgetTester tester, String name) async {
  await tester.ensureVisible(key(name));
  await tester.tap(key(name));
  await tester.pumpAndSettle();
}

Future<AtlasState> edit(
  WidgetTester tester, {
  Size size = const Size(360, 760),
  AppLanguage language = AppLanguage.zh,
  MemoryPreferences? prefs,
}) async {
  final desk = await openAtlas(
    tester,
    size: size,
    preferences: prefs,
    supportsSteam: false,
    appearance: TestAppearanceRepository(value: Appearance(language: language)),
  );
  desk.select(Section.settings);
  await tester.pumpAndSettle();
  await tap(tester, 'edit-bottom-navigation');
  return desk;
}

void main() {
  final android = TargetPlatformVariant.only(TargetPlatform.android);

  test('空配置、旧配置和损坏字段不会丢失固定位置或创建重复页面', () async {
    for (final raw in [
      null,
      false,
      ['home', 'more', 'unknown'],
      <String>[],
      1,
    ]) {
      expect(
        BottomLayout.fromJson(raw).shortcuts,
        const BottomLayout.defaults().shortcuts,
      );
    }
    final layout = BottomLayout.fromJson([
      123,
      'home',
      'guides',
      'guides',
      'catalog',
      'stats',
      'settings',
    ]);
    expect(layout.pages, [
      Section.home,
      Section.guides,
      Section.catalog,
      Section.stats,
    ]);
    expect(layout.add(Section.matches), same(layout));
    expect(layout.place(Section.home, 1), same(layout));
    expect(layout.place(Section.about, 3), same(layout));
    final only = layout.remove(Section.stats).remove(Section.catalog);
    expect(only.remove(Section.guides), same(only));
    expect(only.add(Section.guides), same(only));
    final local = LocalLibrary(MemoryPreferences());
    await local.save(
      const Library()
          .setBottomLayout(only)
          .link(42)
          .remember(123)
          .clearRecent(),
    );
    expect((await local.load()).bottomLayout.pages, [
      Section.home,
      Section.guides,
    ]);
  });

  testWidgets('底栏指示器跟手，取消不跳页，松手后只打开落点页面', (tester) async {
    final desk = await openAtlas(
      tester,
      size: const Size(360, 740),
      supportsSteam: false,
    );
    tester.view.systemGestureInsets = const FakeViewPadding(bottom: 42);
    addTearDown(tester.view.resetSystemGestureInsets);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(key('bottom-navigation')).dy,
      lessThanOrEqualTo(740 - 42),
    );
    final start = tester.getCenter(key('bottom-home'));
    final end = tester.getCenter(key('bottom-stats'));
    final first = await tester.startGesture(start);
    await first.moveBy(const Offset(32, 0));
    await first.moveTo(tester.getCenter(key('bottom-profile')));
    await tester.pumpAndSettle();
    expect(desk.section, Section.home);
    expect(tester.getCenter(key('bottom-indicator')).dx, greaterThan(start.dx));
    await first.cancel();
    await tester.pumpAndSettle();
    expect(desk.section, Section.home);
    expect(tester.getCenter(key('bottom-indicator')).dx, closeTo(start.dx, .1));
    final drag = await tester.startGesture(start);
    await drag.moveBy(const Offset(34, 0));
    await drag.moveTo(end);
    await tester.pump();
    expect(desk.mountedPages, {Section.home});
    await drag.up();
    await tester.pumpAndSettle();
    expect(desk.section, Section.stats);
    expect(desk.mountedPages, {Section.home, Section.stats});
    await tester.dragFrom(end, start - end);
    await tester.pumpAndSettle();
    expect(desk.section, Section.home);
    await tap(tester, 'more-pages');
    await tap(tester, 'more-settings');
    expect(desk.section, Section.settings);
  }, variant: android);

  testWidgets('拖动交换预览和实际顺序一致，固定区域拒绝落点，其他页面可替换', (tester) async {
    final prefs = MemoryPreferences();
    final desk = await edit(tester, prefs: prefs);
    List<Section> shortcuts() => desk.library.bottomLayout.shortcuts;
    Offset center(String name) => tester.getCenter(key(name));
    final left = center('nav-slot-profile');
    final right = center('nav-slot-stats');
    final drag = await tester.startGesture(left);
    await drag.moveBy(const Offset(25, 0));
    await drag.moveTo(right);
    await tester.pumpAndSettle();
    expect(center('nav-slot-stats').dx, closeTo(left.dx, .5));
    expect(shortcuts(), const BottomLayout.defaults().shortcuts);
    await drag.up();
    await tester.pumpAndSettle();
    expect(shortcuts(), [Section.stats, Section.matches, Section.profile]);
    await tester.dragFrom(left, const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(shortcuts(), [Section.stats, Section.matches, Section.profile]);
    final from = center('nav-choice-catalog');
    await tester.dragFrom(from, left - from);
    await tester.pumpAndSettle();
    expect(shortcuts(), [Section.catalog, Section.matches, Section.profile]);
    expect(
      (await LocalLibrary(prefs).load()).bottomLayout.shortcuts,
      shortcuts(),
    );
    await tap(tester, 'nav-done');
    expect(key('bottom-catalog'), findsOneWidget);
    await tap(tester, 'more-pages');
    expect(key('more-stats'), findsOneWidget);
    expect(key('more-catalog'), findsNothing);
    await tap(tester, 'more-stats');
    expect(desk.section, Section.stats);
  }, variant: android);

  for (final (language, size) in [
    (AppLanguage.zh, const Size(360, 740)),
    (AppLanguage.en, const Size(320, 568)),
  ]) {
    testWidgets('$language $size 可操作 3 至 5 个位置并重置', (tester) async {
      final desk = await edit(tester, size: size, language: language);
      await tap(tester, 'nav-remove-profile');
      await tap(tester, 'nav-remove-matches');
      expect(key('nav-remove-stats'), findsNothing);
      expect(desk.library.bottomLayout.pages, [Section.home, Section.stats]);
      await tap(tester, 'nav-choice-catalog');
      await tap(tester, 'nav-choice-guides');
      expect(desk.library.bottomLayout.pages, [
        Section.home,
        Section.stats,
        Section.catalog,
        Section.guides,
      ]);
      await tap(tester, 'nav-slot-stats');
      await tap(tester, 'nav-choice-leaderboard');
      expect(desk.library.bottomLayout.pages, [
        Section.home,
        Section.leaderboard,
        Section.catalog,
        Section.guides,
      ]);
      await tap(tester, 'nav-defaults');
      await tap(tester, 'nav-done');
      expect(
        desk.library.bottomLayout.pages,
        const BottomLayout.defaults().pages,
      );
      expect(key('bottom-home'), findsOneWidget);
      expect(key('more-pages'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, variant: android);
  }
}
