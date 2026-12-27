import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';
import '../support/gallery_host.dart';

void main() {
  for (final language in AppLanguage.values) {
    for (final viewport in [
      (1180.0, 800.0, 1.0),
      (1600.0, 1024.0, 1.0),
      (1040.0, 720.0, 1.0),
      (840.0, 620.0, 1.25),
      (680.0, 500.0, 1.5),
      (480.0, 460.0, 1.0),
      (340.0, 360.0, 1.0),
    ]) {
      testWidgets('$language 窗口和系统字体缩放 $viewport 下可查看个人信息和切换页面', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = viewport.$3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final prefs = MemoryPreferences();
        await LocalLibrary(prefs).save(const Library(linkedAccount: 42));
        final desk = await openAtlas(
          tester,
          preferences: prefs,
          appearance: TestAppearanceRepository(
            value: Appearance(language: language),
          ),
          size: Size(viewport.$1, viewport.$2),
        );
        for (final s in Section.values) {
          desk.select(s);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: s.name);
        }
        if (viewport.$1 >= 660) {
          desk.select(Section.matches);
          await tester.pumpAndSettle();
          final toggle = find.byKey(const Key('sidebar-toggle'));
          await tester.tap(toggle);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 85));
          await tester.tap(toggle);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '连续切换侧栏');
        }
        desk.openSearch();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
