import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/item_shelf.dart';

void main() {
  ItemEntry sample(
    int id,
    String category,
    int? cost, {
    int tier = 1,
    ItemKind kind = ItemKind.standard,
  }) => ItemEntry(
    id: id,
    key: 'mod_$id',
    name: '示例$id',
    image: null,
    description: '',
    category: category,
    cost: cost,
    inShop: kind == ItemKind.standard,
    kind: kind,
    tier: tier,
  );

  test('按售价排序，按实际系别分列，特殊物品保留各自的无价分组', () {
    final shelf = ItemShelf([
      sample(1, '活力', 1600, tier: 2),
      sample(2, '武器', 800),
      sample(3, '元灵', 800),
      sample(4, '活力', null, tier: 5, kind: ItemKind.legendary),
      sample(5, '元灵', null, kind: ItemKind.holiday),
      sample(6, '装备', null, kind: ItemKind.holiday),
    ]);
    expect(shelf.bands.map((b) => b.cost), [800, 1600, null, null]);
    expect(shelf.bands.last.special, ItemKind.holiday);
    expect(shelf.lanes, ['武器', '元灵', '活力', '装备']);
    expect(shelf.count(), 6);
    expect(shelf.count('元灵'), 2);
    expect(shelf.items(shelf.bands.first, '武器').single.id, 2);
    expect(shelf.items(shelf.bands.last, '装备').single.id, 6);
    expect(shelf.items(shelf.bands.first, '活力'), isEmpty);
  });

  test('搜索结果为空时仍可取消类别筛选，分类与阶级交集不串列', () {
    final rows = [
      sample(1, '武器', 800),
      sample(2, '元灵', 1600, tier: 2),
      sample(3, '活力', 3200, tier: 3),
    ];
    final empty = ItemShelf(rows, search: '示例3', tier: 2);
    expect(empty.bands, isEmpty);
    expect(empty.lanes, ItemShelf.categories);
    expect(ItemShelf(rows, search: '示例2', tier: 2).count('元灵'), 1);
  });
}
