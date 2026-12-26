import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';

void main() {
  for (final viewport in [
    (1180.0, 800.0, 1.0),
    (840.0, 620.0, 1.25),
    (680.0, 500.0, 1.5),
    (480.0, 460.0, 1.0),
    (340.0, 360.0, 1.0),
  ]) {
    testWidgets('窗口和系统字体缩放 $viewport 下可查看个人信息和切换页面', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = viewport.$3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final prefs = MemoryPreferences();
      await LocalLibrary(prefs).save(const Library(linkedAccount: 42));
      final desk = await openAtlas(
        tester,
        preferences: prefs,
        size: Size(viewport.$1, viewport.$2),
      );
      for (final s in Section.values) {
        desk.select(s);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: s.name);
      }
      desk.openSearch();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
