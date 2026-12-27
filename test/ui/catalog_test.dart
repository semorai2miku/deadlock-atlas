import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';

void main() {
  testWidgets('普通商店过滤特殊条目，五类可切换，同一件装备可比较增强与异化', (tester) async {
    final desk = await openAtlas(tester);
    desk.select(Section.catalog);
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      await tester.tap(find.text(label).hitTestable().last);
      await tester.pumpAndSettle();
    }

    expect(find.byKey(const Key('wiki-items')), findsOneWidget);
    expect(
      tester.getCenter(find.text('物品')).dx,
      lessThan(tester.getCenter(find.text('英雄')).dx),
    );
    expect(find.text('2 件'), findsOneWidget);
    expect(find.text('旧版装备'), findsNothing);
    expect(find.text('传说样品'), findsNothing);
    await tap('传说物品');
    expect(find.text('传说样品'), findsOneWidget);
    expect(find.textContaining('9999'), findsNothing);
    await tap('圣诞特供');
    await tap('暖手宝');
    expect(find.textContaining('中文暂译'), findsOneWidget);
    expect(find.text('预热后射速'), findsOneWidget);
    await tester.tap(find.byKey(const Key('close-item')));
    await tester.pumpAndSettle();
    await tap('增强物品');
    await tap('扩容弹匣');
    expect(find.text('30% → 60%'), findsOneWidget);
    await tap('异化物品');
    expect(find.text('30% → 100%'), findsOneWidget);
    await tap('快手连发');
    expect(find.text('合成材料'), findsOneWidget);
    expect(find.byKey(const Key('item-detail')), findsOneWidget);
    await tester.tap(find.byTooltip('上一件物品'));
    await tester.pumpAndSettle();
    expect(find.text('30% → 100%'), findsOneWidget);
    expect(find.text('可升级为'), findsOneWidget);
    expect(find.text('常用英雄'), findsNothing);
    expect(find.textContaining('模拟出装'), findsNothing);
    expect(find.textContaining('资料来自'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('related-3')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('related-2')));
    await tester.pumpAndSettle();
    expect(find.text('30% → 100%'), findsOneWidget);
    expect(find.byTooltip('上一件物品'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('小窗口的物品筛选避免高度溢出，技能说明可以滚动', (tester) async {
    final desk = await openAtlas(tester, size: const Size(340, 360));
    desk.select(Section.catalog);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('item-kind')), findsOneWidget);
    await tester.tap(find.text('英雄').hitTestable().first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('炽焱').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
