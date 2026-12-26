import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';

void main() {
  final trigger = find.byKey(const Key('choice'));
  final menu = find.byKey(const Key('luma-options'));
  Widget example(
    ValueChanged<int> choose, {
    bool animate = true,
    Alignment align = Alignment.center,
  }) => MaterialApp(
    theme: LumaTheme.build(),
    home: Scaffold(
      body: Align(
        alignment: align,
        child: MediaQuery(
          data: MediaQueryData(
            size: const Size(800, 600),
            disableAnimations: !animate,
          ),
          child: LumaSelect<int>(
            key: const Key('choice'),
            value: 40,
            options: List.generate(1000, (i) => i),
            label: (n) => '样本 $n',
            onChanged: choose,
          ),
        ),
      ),
    ),
  );
  testWidgets('长列表延迟创建并定位当前值，底部菜单向上展开，键盘选中', (tester) async {
    int? chosen;
    await tester.pumpWidget(
      example((i) => chosen = i, align: Alignment.bottomRight),
    );
    expect(find.text('样本 41'), findsNothing);
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomRight(menu).dy,
      lessThan(tester.getTopLeft(trigger).dy),
    );
    expect(tester.getBottomRight(menu).dx, lessThanOrEqualTo(800));
    expect(find.text('样本 40').hitTestable(), findsNWidgets(2));
    expect(find.text('样本 500'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(chosen, 41);
    expect(menu, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('快速反向开合可恢复，Esc 与外部点击不改变选择，关闭动效后立即收起', (tester) async {
    int? chosen;
    await tester.pumpWidget(example((i) => chosen = i));
    await tester.tap(trigger);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 55));
    expect(menu, findsOneWidget);
    await tester.tap(trigger);
    await tester.pump(const Duration(milliseconds: 8));
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    expect(menu, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(menu, findsNothing);
    await tester.pumpWidget(example((i) => chosen = i, animate: false));
    await tester.tap(trigger);
    await tester.pump();
    expect(menu, findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pump();
    expect(menu, findsNothing);
    expect(chosen, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('出装的英雄选择带头像，支持拼音，点选后仅切换当前英雄', (tester) async {
    final desk = await openAtlas(tester);
    desk.select(Section.guides);
    await tester.pumpAndSettle();
    final hero = find.byKey(const Key('guide-hero'));
    expect(tester.getSize(hero).width, lessThan(230));
    expect(
      find.descendant(of: hero, matching: find.byType(HeroIcon)),
      findsOneWidget,
    );
    await tester.tap(hero);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: menu, matching: find.byType(HeroIcon)),
      findsWidgets,
    );
    await tester.enterText(
      find.byKey(const Key('guide-hero-search')),
      'chiyan',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('hero-option-2')), findsNothing);
    expect(find.byKey(const Key('hero-option-1')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('guide-hero-search')), '柒');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('hero-option-2')));
    await tester.pumpAndSettle();
    expect(desk.selectedHero, 2);
    expect(
      find.descendant(
        of: hero,
        matching: find.byWidgetPredicate(
          (w) =>
              w is Text && w.data == '柒' && w.overflow == TextOverflow.ellipsis,
        ),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('头像选择器保留搜索焦点时可键盘确认，选中后恢复触发按钮', (tester) async {
    final desk = await openAtlas(tester);
    desk.select(Section.guides);
    await tester.pumpAndSettle();
    final hero = find.byKey(const Key('guide-hero'));
    await tester.tap(hero);
    await tester.pumpAndSettle();
    final search = find.byKey(const Key('guide-hero-search'));
    expect(tester.widget<TextField>(search).focusNode!.hasFocus, isTrue);
    final before = desk.selectedHero;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(menu, findsNothing);
    expect(desk.selectedHero, isNot(before));
    final button = find.descendant(
      of: hero,
      matching: find.byType(OutlinedButton),
    );
    expect(tester.widget<OutlinedButton>(button).focusNode!.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(menu, findsOneWidget);
    await tester.enterText(search, '不存在的英雄');
    await tester.pump();
    expect(find.text('没有匹配项'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(menu, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
