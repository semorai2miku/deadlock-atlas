import 'package:luma/src/atlas/catalog.dart';

/// 同价装备横向对照。非商店物品按实际类型和阶级分组，绝不把占位价格当售价。
typedef ItemBand = ({int? cost, ItemKind? special, int? tier});

final class ItemShelf {
  ItemShelf(
    Iterable<ItemEntry> items, {
    String search = '',
    int tier = 0,
    Set<String> wikiMatches = const {},
  }) {
    for (final item in items) {
      _counts.putIfAbsent(item.category, () => 0);
      if (tier != 0 && tier != item.tier) continue;
      if (!wikiMatches.contains(item.key) && !item.matches(search)) continue;
      final cost = item.cost;
      final ItemBand band = (
        cost: cost,
        special: cost == null ? item.kind : null,
        tier: cost == null ? item.tier : null,
      );
      final group = _groups[band] ??= {};
      (group[item.category] ??= []).add(item);
      _counts.update(item.category, (n) => n + 1);
    }
  }

  static const categories = ['武器', '元灵', '活力'];
  final _counts = <String, int>{};
  final _groups = <ItemBand, Map<String, List<ItemEntry>>>{};

  List<String> get lanes => [
    if (categories.any(_counts.containsKey) || _counts.isEmpty) ...categories,
    ..._counts.keys.where((s) => !categories.contains(s)),
  ];
  int count([String? category]) => category == null
      ? _counts.values.fold(0, (total, n) => total + n)
      : _counts[category] ?? 0;
  List<ItemBand> get bands => _groups.keys.toList()
    ..sort((a, b) {
      if (a.cost != null && b.cost != null) return a.cost!.compareTo(b.cost!);
      if (a.cost != null) return -1;
      if (b.cost != null) return 1;
      final type = (a.special?.index ?? 0).compareTo(b.special?.index ?? 0);
      return type != 0 ? type : (a.tier ?? 0).compareTo(b.tier ?? 0);
    });
  List<ItemEntry> items(ItemBand band, String category) =>
      _groups[band]?[category] ?? const [];
}
