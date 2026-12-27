import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/app/appearance_controller.dart';
import 'package:luma/src/app/theme_transition.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';

void main() {
  final fade = find.byKey(const Key('theme-fade'));
  final surface = find.byType(ThemeTransition);

  Future<void> use(
    WidgetTester tester,
    AppearanceMode mode, {
    bool animate = true,
  }) async {
    final host = ProviderScope.containerOf(
      tester.element(surface),
      listen: false,
    );
    await host
        .read(appearanceProvider.notifier)
        .apply(Appearance(mode: mode, animate: animate));
    await tester.pump();
  }

  testWidgets('不可见页冻结颜色、选区、密度，切回时一次性同步', (tester) async {
    final frames = <Brightness>[];
    final body = Builder(
      builder: (ctx) {
        frames.add(Theme.of(ctx).brightness);
        DefaultSelectionStyle.of(ctx);
        return ColoredBox(color: ctx.luma.canvas);
      },
    );
    Future<void> show(Brightness brightness, bool active) => tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.build(brightness: brightness),
        themeAnimationStyle: AnimationStyle.noAnimation,
        home: PageTheme(
          active: active,
          child: LumaRetainedPage(active: active, compact: false, child: body),
        ),
      ),
    );
    await show(Brightness.dark, true);
    await show(Brightness.dark, false);
    frames.clear();
    await show(Brightness.light, false);
    expect(frames, isEmpty);
    await show(Brightness.light, true);
    expect(frames, [Brightness.light]);
  });

  testWidgets('窗口缩放不更新后台页的尺寸，切回后使用最新窗口尺寸', (tester) async {
    final sizes = <Size>[];
    final body = Builder(
      builder: (context) {
        sizes.add(MediaQuery.sizeOf(context));
        return const SizedBox.expand();
      },
    );
    Future<void> show(bool active, double width) => tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: Size(width, 640)),
          child: PageTheme(active: active, child: body),
        ),
      ),
    );
    await show(true, 840);
    await show(false, 840);
    sizes.clear();
    for (var i = 0; i < 12; i++) {
      await show(false, 1000 + i * 5);
    }
    expect(sizes, isEmpty);
    await show(true, 1100);
    expect(sizes, [const Size(1100, 640)]);
  });

  testWidgets('主题只切换一次，快速往返时仅保留一帧过渡图，结束后释放', (tester) async {
    final desk = await openAtlas(tester);
    desk.select(Section.settings);
    await tester.pumpAndSettle();
    Brightness brightness(bool active) {
      final page = find
          .byWidgetPredicate(
            (w) => w is PageTheme && w.active == active,
            skipOffstage: false,
          )
          .first;
      final theme = find
          .descendant(
            of: page,
            matching: find.byType(Theme, skipOffstage: false),
            skipOffstage: false,
          )
          .first;
      return tester.widget<Theme>(theme).data.brightness;
    }

    expect(brightness(true), Brightness.dark);
    expect(fade, findsNothing);
    for (var i = 0; i < 3; i++) {
      await use(tester, i.isEven ? AppearanceMode.light : AppearanceMode.dark);
      expect(brightness(true), i.isEven ? Brightness.light : Brightness.dark);
      expect(brightness(false), Brightness.dark);
      expect(fade, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 64));
      expect(
        tester.widget<FadeTransition>(fade).opacity.value,
        inExclusiveRange(0, 1),
      );
    }
    await tester.pumpAndSettle();
    expect(fade, findsNothing);
    desk.select(Section.home);
    await tester.pumpAndSettle();
    expect(brightness(true), Brightness.light);
    expect(tester.takeException(), isNull);
  });

  testWidgets('禁用动画与缩放中的窗口不会残留旧主题遮罩', (tester) async {
    await openAtlas(tester);
    await use(tester, AppearanceMode.light, animate: false);
    expect(fade, findsNothing);
    await use(tester, AppearanceMode.light);
    await tester.pumpAndSettle();
    await use(tester, AppearanceMode.dark);
    expect(fade, findsOneWidget);
    tester.view.physicalSize = const Size(796, 660);
    await tester.pump();
    expect(fade, findsNothing);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
