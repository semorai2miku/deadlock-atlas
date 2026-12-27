import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';
import '../support/gallery_host.dart';

void main() {
  void phoneTest(String name, WidgetTesterCallback body) {
    testWidgets(
      name,
      body,
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }

  for (final (size, language, scale) in const [
    (Size(320, 568), AppLanguage.zh, 1.0),
    (Size(360, 760), AppLanguage.en, 1.0),
    (Size(390, 844), AppLanguage.zh, 1.25),
    (Size(760, 360), AppLanguage.zh, 1.0),
    (Size(800, 1120), AppLanguage.en, 1.0),
  ]) {
    phoneTest('Android $language $size 字号 $scale 可访问全部一级界面', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final prefs = MemoryPreferences();
      await LocalLibrary(prefs).save(const Library(linkedAccount: 42));
      final state = await openAtlas(
        tester,
        preferences: prefs,
        appearance: TestAppearanceRepository(
          value: Appearance(language: language),
        ),
        supportsSteam: false,
        size: size,
      );
      for (final section in Section.values) {
        state.select(section);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: section.name);
        expect(find.byKey(const Key('export-guide')), findsNothing);
        expect(find.text('退出时最小化'), findsNothing);
      }
    });
  }

  phoneTest('关联 Steam 不请求设备上的桌面客户端，输入时避开键盘', (tester) async {
    final state = await openAtlas(
      tester,
      size: const Size(360, 740),
      supportsSteam: false,
    );
    state.select(Section.profile);
    await tester.pumpAndSettle();
    expect(find.text('识别本机 Steam'), findsNothing);
    await tester.tap(find.text('关联 Steam 账号'));
    await tester.pumpAndSettle();
    expect(find.text('识别本机 Steam'), findsNothing);
    tester.view.viewInsets = const FakeViewPadding(bottom: 316);
    addTearDown(tester.view.resetViewInsets);
    await tester.enterText(find.byType(TextField).hitTestable(), '42');
    await tester.pumpAndSettle();
    expect(find.text('确认关联').hitTestable(), findsOneWidget);
    await tester.tap(find.text('确认关联'));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(state.library.linkedAccount, 42);
  });

  phoneTest('手机筛选后可在最近对局旁清空，不为操作另起一行', (tester) async {
    final state = await openAtlas(
      tester,
      size: const Size(360, 760),
      supportsSteam: false,
    );
    state.viewPlayer(42);
    await tester.pumpAndSettle();
    final mode = find.byKey(const Key('filter-mode'));
    await tester.ensureVisible(mode);
    await tester.tap(mode);
    await tester.pumpAndSettle();
    await tester.tap(find.text('天梯').hitTestable().first);
    await tester.pumpAndSettle();
    final reset = find.byTooltip('清空筛选');
    expect(reset.hitTestable(), findsOneWidget);
    expect(tester.getCenter(reset).dy, lessThan(tester.getTopLeft(mode).dy));
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(reset, findsNothing);
    expect(find.text('全部模式'), findsOneWidget);
  });

  phoneTest('系统返回先收起当前子页，回到首页后取消编辑', (tester) async {
    final desk = await openAtlas(
      tester,
      size: const Size(360, 740),
      supportsSteam: false,
    );
    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    desk.viewPlayer(77);
    await tester.pumpAndSettle();
    await back();
    expect(desk.current, isNull);
    expect(desk.section, Section.matches);
    desk.showSavedGuides();
    await tester.pumpAndSettle();
    await back();
    expect(desk.section, Section.guides);
    expect(desk.personalGuides, isFalse);
    await back();
    expect(desk.section, Section.home);
    await tester.tap(find.byKey(const Key('edit-home')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('save-home')), findsOneWidget);
    await back();
    expect(find.byKey(const Key('edit-home')), findsOneWidget);
  });
}
