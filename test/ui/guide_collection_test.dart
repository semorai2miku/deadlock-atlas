import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';

class _Builds extends SampleFeeds {
  @override
  Object sample(Uri uri) {
    if (uri.path.endsWith('/hero-build-stats')) {
      return [
        for (var i = 1; i <= 60; i++)
          {
            'hero_id': 1,
            'hero_build_id': i,
            'matches': 900 - i,
            'players': 140,
            'wins': 400,
            'losses': 500 - i,
          },
      ];
    }
    if (!uri.path.endsWith('/builds')) return super.sample(uri);
    return [
      for (var i = 1; i <= 60; i++)
        {
          'num_favorites': 610 - i,
          'hero_build': {
            'hero_id': 1,
            'hero_build_id': i,
            'name': 'Route $i',
            'details': {
              'mod_categories': [
                for (final name in ['First', 'Next', 'Finish', 'Flex'])
                  {
                    'name': name,
                    'optional': name == 'Flex',
                    'mods': [
                      {'ability_id': name == 'Flex' ? 3 : 2},
                    ],
                  },
              ],
            },
          },
        },
    ];
  }
}

const original = SavedGuide(1, 1, 'Author', '', [
  GuideSection('Flex', [3], '', optional: true),
]);
const personal = SavedGuide(1, 1, 'Mine', 'Private', [
  GuideSection('Core', [2], ''),
]);

void main() {
  Finder key(String id) => find.byKey(ValueKey(id));
  Future<void> tap(WidgetTester tester, Finder where) async {
    await tester.ensureVisible(where);
    await tester.tap(where);
    await tester.pumpAndSettle();
  }

  test('已有方案保留为副本，收藏按英雄与编号区分，清缓存或取消收藏不修改副本', () async {
    final storage = LocalLibrary(MemoryPreferences());
    await storage.save(const Library(guides: [personal]));
    final old = await storage.load();
    expect(old.bookmarks, isEmpty);
    expect(old.guides.single.note, 'Private');
    final next = old
        .bookmark(original)
        .bookmark(original)
        .bookmark(const SavedGuide(2, 1, 'Other', '', []))
        .link(42)
        .remember(73)
        .forget(73)
        .arrange(old.dashboard)
        .clearRecent();
    await storage.save(next);
    final loaded = await storage.load();
    expect(loaded.bookmarks, hasLength(2));
    expect(loaded.bookmarks.last.sections.single.optional, isTrue);
    final unstarred = loaded.bookmark(original, remove: true);
    expect(unstarred.bookmarked(1, 1), isFalse);
    expect(unstarred.bookmarked(2, 1), isTrue);
    expect(unstarred.find(1, 1)!.note, 'Private');
    expect(loaded.put(personal, remove: true).bookmarked(1, 1), isTrue);
    expect(
      () => loaded.bookmark(SavedGuide.draft(1, 'New', [])),
      throwsArgumentError,
    );
  });

  testWidgets('收藏按英雄分组并单独筛选，切换原方案和副本后保留筛选', (tester) async {
    final desk = await openAtlas(tester);
    desk.showBuilds(1);
    await tester.pumpAndSettle();
    await desk.change(
      (v) => v
          .bookmark(original)
          .bookmark(const SavedGuide(2, 2, 'Other', '', []))
          .bookmark(const SavedGuide(1, 3, 'Most recent', '', []))
          .put(personal)
          .put(const SavedGuide(2, 4, 'Hero 2', '', [])),
    );
    desk.showSavedGuides();
    await tester.pumpAndSettle();
    expect(key('saved-heading-1'), findsOneWidget);
    expect(key('saved-heading-2'), findsOneWidget);
    double top(String id) => tester.getTopLeft(key(id)).dy;
    expect(top('stored-false-1-3'), lessThan(top('stored-false-1-1')));
    expect(top('stored-false-1-1'), lessThan(top('saved-heading-2')));
    await tap(tester, key('saved-hero'));
    await tap(tester, key('hero-option-2'));
    expect(key('stored-false-2-2'), findsOneWidget);
    expect(key('stored-false-1-3'), findsNothing);
    await tap(tester, key('saved-copies'));
    expect(key('stored-true-2-4'), findsOneWidget);
    expect(key('stored-true-1-1'), findsNothing);
    await tap(tester, key('stored-true-2-4'));
    await tap(tester, find.byTooltip('返回'));
    expect(key('stored-true-2-4'), findsOneWidget);
    expect(key('stored-true-1-1'), findsNothing);
    expect(desk.selectedHero, 1);
    await tap(tester, key('saved-hero'));
    await tap(tester, key('hero-option-null'));
    expect(key('stored-true-1-1'), findsOneWidget);
    await tap(tester, key('back-to-community'));
    expect(desk.selectedHero, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('大型出装只构建邻近分组，滚动到末尾再返回保留修改', (tester) async {
    final desk = await openAtlas(tester);
    final heavy = SavedGuide(1, -74, 'Workshop', '', [
      for (var i = 0; i < 16; i++)
        GuideSection('Group $i', List.filled(10, 2), ''),
    ]);
    await desk.change((v) => v.put(heavy));
    desk.showSavedGuides();
    await tester.pumpAndSettle();
    await tap(tester, key('stored-true-1--74'));
    final scroll = find
        .descendant(of: key('guide-scroll'), matching: find.byType(Scrollable))
        .first;
    expect(key('equipment-section-0'), findsOneWidget);
    expect(key('equipment-section-15'), findsNothing);
    await tester.enterText(key('guide-note'), 'Test note');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      key('equipment-section-15'),
      470,
      scrollable: scroll,
    );
    await tester.pumpAndSettle();
    expect(key('equipment-section-0'), findsNothing);
    await tap(tester, key('skill-step-1'));
    tester.state<ScrollableState>(scroll).position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(key('guide-note')).controller!.text,
      'Test note',
    );
    await tap(tester, find.text('保存修改'));
    expect(desk.library.guides.single.steps, hasLength(1));
    expect(desk.library.guides.single.note, 'Test note');
    expect(tester.takeException(), isNull);
  });

  testWidgets('社区出装只在翻页按钮区域拦截触摸，末张出装能滚到浮层上方', (tester) async {
    final desk = await openAtlas(
      tester,
      sample: _Builds(),
      size: const Size(360, 760),
      supportsSteam: false,
    );
    desk.showBuilds(1);
    await tester.pumpAndSettle();
    final list = find
        .ancestor(of: key('community-guide-1'), matching: find.byType(ListView))
        .first;
    final scroll = tester
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)).first,
        )
        .position;
    final pager = tester.getRect(key('floating-pager'));
    final nav = tester.getRect(key('bottom-navigation'));
    expect(pager.width, lessThan(170));
    expect(pager.bottom, lessThan(nav.top));
    expect(tester.getBottomLeft(list).dy, greaterThan(nav.bottom));
    await tester.dragFrom(Offset(45, pager.center.dy), const Offset(0, -145));
    await tester.pumpAndSettle();
    expect(scroll.pixels, greaterThan(50));
    scroll.jumpTo(scroll.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(key('community-guide-12').hitTestable(), findsOneWidget);
    expect(
      tester.getBottomLeft(key('community-guide-12')).dy,
      lessThan(pager.top),
    );
    await tester.tap(find.byTooltip('下一页'));
    await tester.pumpAndSettle();
    expect(key('community-guide-13').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('第四页进入收藏再返回，保留页码、列表位置与搜索框，原列表不重新请求', (tester) async {
    final service = _Builds();
    final desk = await openAtlas(tester, sample: service);
    desk.showBuilds(1);
    await tester.pumpAndSettle();
    for (var page = 1; page < 4; page++) {
      await tap(tester, find.byTooltip('下一页'));
    }
    expect(find.text('Route 37'), findsOneWidget);
    await tester.enterText(key('guide-search'), '不提交的关键词');
    await tester.pumpAndSettle();
    final list = find
        .ancestor(of: find.text('Route 37'), matching: find.byType(ListView))
        .first;
    final scroll = tester.state<ScrollableState>(
      find.descendant(of: list, matching: find.byType(Scrollable)).first,
    );
    scroll.position.jumpTo(232);
    await tester.pumpAndSettle();
    final before = scroll.position.pixels;
    expect(before, greaterThan(150));
    final queries = service.paths.where((v) => v.endsWith('/graphql')).length;
    await tap(tester, key('saved-guides'));
    await tap(tester, key('back-to-community'));
    expect(find.text('不提交的关键词'), findsOneWidget);
    expect(scroll.mounted, isTrue);
    expect(scroll.position.pixels, closeTo(before, .01));
    expect(find.text('4'), findsOneWidget);
    expect(
      service.paths.where((v) => v.endsWith('/graphql')),
      hasLength(queries),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('常规与可选可筛选，原方案收藏和副本各自独立', (tester) async {
    final desk = await openAtlas(tester, sample: _Builds());
    desk.showBuilds(1);
    await tester.pumpAndSettle();
    expect(find.text('可选'), findsWidgets);
    await tap(tester, key('bookmark-1-1'));
    expect(desk.library.guides, isEmpty);
    expect(desk.library.bookmarks.single.id, 1);
    await tap(tester, find.text('Route 1'));
    await tap(tester, key('equipment-kind-true'));
    expect(key('equipment-section-3'), findsOneWidget);
    expect(key('equipment-section-0'), findsNothing);
    await tap(tester, key('equipment-kind-false'));
    expect(key('equipment-section-0'), findsOneWidget);
    expect(key('equipment-section-3'), findsNothing);
    await tap(tester, find.text('保存'));
    expect(desk.library.guides.single.sections.last.optional, isTrue);
    await desk.change((v) => v.put(personal));
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('返回'));
    await tap(tester, key('saved-guides'));
    await tap(tester, key('stored-false-1-1'));
    expect(find.text('Route 1'), findsOneWidget);
    expect(key('guide-name'), findsNothing);
    expect(find.text('编辑我的副本'), findsNothing);
    await tap(tester, key('bookmark-1-1'));
    expect(desk.library.bookmarks, isEmpty);
    expect(desk.library.guides.single.name, 'Mine');
    await tap(tester, find.byTooltip('返回'));
    await tap(tester, key('saved-copies'));
    await tap(tester, key('stored-true-1-1'));
    expect(
      tester.widget<TextField>(key('guide-name')).controller!.text,
      'Mine',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('从首页首次进入收藏时不加载社区，返回时再请求，离线原条目可读', (tester) async {
    final service = _Builds();
    final desk = await openAtlas(tester, sample: service);
    await desk.change((v) => v.bookmark(original));
    service.offline = true;
    desk.showSavedGuides();
    await tester.pumpAndSettle();
    expect(
      service.paths.where((v) => v.endsWith('/hero-build-stats')),
      isEmpty,
    );
    await tap(tester, key('stored-false-1-1'));
    expect(find.text('Author'), findsOneWidget);
    expect(key('guide-name'), findsNothing);
    await tap(tester, find.byTooltip('返回'));
    service.offline = false;
    await tap(tester, key('back-to-community'));
    expect(desk.section, Section.guides);
    expect(key('guide-search'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('小窗口中收藏列表仍能看出可选装备和常规装备，返回入口在标题左侧', (tester) async {
    final desk = await openAtlas(
      tester,
      sample: _Builds(),
      size: const Size(340, 740),
    );
    await desk.change(
      (v) => v.bookmark(
        const SavedGuide(1, 1, 'Test', '', [
          GuideSection('First', [2], ''),
          GuideSection('Flex', [3], '', optional: true),
        ]),
      ),
    );
    desk.showSavedGuides();
    await tester.pumpAndSettle();
    expect(find.text('常规'), findsOneWidget);
    expect(find.text('可选'), findsOneWidget);
    await tap(tester, find.byTooltip('返回'));
    expect(key('guide-search'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
