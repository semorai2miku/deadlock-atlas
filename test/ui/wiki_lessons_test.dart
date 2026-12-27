import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/atlas/wiki_examples.dart';
import 'package:luma/src/atlas_storage/wiki_archive.dart';
import 'package:luma/src/desk/lesson/elements.dart';
import 'package:luma/src/desk/lesson/lesson.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';
import '../support/gallery_host.dart';
import '../support/wiki_data.dart';

void main() {
  final wiki = WikiArchive.open('assets/wiki/atlas.sqlite')!;
  tearDownAll(wiki.close);
  Finder key(String id) => find.byKey(ValueKey(id));

  Future<void> open(WidgetTester tester, AppLanguage language) async {
    final docs = MemoryDocuments();
    seedGuide(docs, wiki);
    final desk = await openAtlas(
      tester,
      documents: docs,
      wiki: wiki,
      appearance: TestAppearanceRepository(
        value: Appearance(language: language),
      ),
      size: const Size(1490, 960),
    );
    await tester.runAsync(() => desk.api.items().open().last);
    desk.select(Section.catalog);
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder button) async {
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 45)),
    );
    await tester.pumpAndSettle();
  }

  test('同类减免按余量计算，屏障先于生命，购买先扣稳固的魂', () {
    expect(
      WikiExamples.hit(incoming: 100, first: 20, second: 25, barrier: 40),
      (reduction: 40.0, absorbed: 40.0, lost: 20.0),
    );
    expect(
      WikiExamples.hit(incoming: 100, first: 25, second: 20, barrier: 90).lost,
      0,
    );
    expect(WikiExamples.purchase(1000, 100, 800), (safe: 100, atRisk: 100));
    expect(WikiExamples.purchase(1000, 200, 900), (safe: 0, atRisk: 100));
    expect([for (var i = 0; i <= 3; i++) WikiExamples.cost(i)], [0, 1, 3, 8]);
  });

  testWidgets('文章试算、技能升档、装备差价和题目均在原页交互并能复位', (tester) async {
    await open(tester, AppLanguage.zh);
    await tap(tester, key('wiki-combat'));
    expect(key('hero-a'), findsOneWidget);
    expect(key('hero-b'), findsOneWidget);
    expect(find.text('含换弹秒伤'), findsOneWidget);
    await tap(tester, key('wiki-topic-resists'));
    String result() =>
        tester.widget<ExampleResult>(key('example-result')).value;
    expect(result(), '60');
    await tester.tapAt(tester.getCenter(key('example-3')));
    await tester.pumpAndSettle();
    expect(result(), '0');
    await tap(tester, key('example-reset'));
    expect(result(), '60');
    expect(key('exercise-reason'), findsNothing);
    await tap(tester, key('exercise-0'));
    expect(key('exercise-reason'), findsOneWidget);
    await tap(tester, find.text('重新选择'));
    expect(key('exercise-reason'), findsNothing);
    await tap(tester, key('wiki-topic-skills'));
    await tap(tester, key('ap-tier-2'));
    expect(find.text('8 / 32'), findsOneWidget);
    await tap(tester, key('skill-demo-2'));
    await tap(tester, key('ap-tier-1'));
    expect(find.text('11 / 32'), findsOneWidget);
    await tap(tester, key('skill-demo-reset'));
    expect(find.text('0 / 32'), findsOneWidget);
    await tap(tester, key('wiki-match'));
    await tap(tester, key('wiki-topic-shop'));
    String price() =>
        tester.widget<ExampleResult>(key('wiki-upgrade-cost')).value;
    expect(price(), '3,200');
    await tap(tester, find.byType(CheckboxListTile).first);
    expect(price(), '2,400');
    expect(
      Navigator.of(tester.element(find.byType(WikiLesson))).canPop(),
      isFalse,
    );
  });

  if (const bool.fromEnvironment('ATLAS_VERIFY_CATALOG')) {
    for (final language in AppLanguage.values) {
      testWidgets('$language 全部机制文章在桌面、紧凑及窄屏大字体布局均可阅读', (tester) async {
        await open(tester, language);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final book = wiki.localized(language);
        for (final chapter in WikiChapter.values) {
          await tap(tester, key('wiki-${chapter.name}'));
          if (chapter == WikiChapter.map) await tap(tester, key('field-guide'));
          for (final topic in book.topics(chapter)) {
            await tap(tester, key('wiki-topic-${topic.id}'));
            expect(
              tester.widget<WikiLesson>(find.byType(WikiLesson)).topic.id,
              topic.id,
            );
            expect(find.byType(ExamplePanel), findsOneWidget, reason: topic.id);
            for (final screen in [const Size(814, 620), const Size(340, 500)]) {
              tester.view.physicalSize = screen;
              tester.platformDispatcher.textScaleFactorTestValue =
                  screen.width < 400 ? 1.5 : 1;
              await tester.pumpAndSettle();
              if (topic.exercise != null) {
                await tap(tester, key('exercise-${topic.exercise!.answer}'));
                expect(key('exercise-reason'), findsOneWidget);
              }
              expect(
                tester.takeException(),
                isNull,
                reason: '${topic.id} $screen',
              );
            }
            tester.view.physicalSize = const Size(1490, 960);
            tester.platformDispatcher.clearTextScaleFactorTestValue();
            await tester.pumpAndSettle();
          }
        }
      }, timeout: const Timeout(Duration(minutes: 5)));
    }
  }
}
