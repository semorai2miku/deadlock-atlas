final class HeroEntry {
  const HeroEntry({
    required this.id,
    required this.name,
    required this.alias,
    required this.icon,
    required this.card,
    required this.role,
    required this.description,
    required this.skills,
  });
  final int id;
  final String name;
  final String alias;
  final String? icon;
  final String? card;
  final String role;
  final String description;
  final List<String> skills;

  bool matches(String text) =>
      name.contains(text.trim()) ||
      alias.toLowerCase().contains(text.trim().toLowerCase());
}

final class ItemEntry {
  const ItemEntry({
    required this.id,
    required this.key,
    required this.name,
    required this.image,
    required this.description,
    required this.category,
    required this.cost,
    required this.inShop,
  });
  final int id;
  final String key;
  final String name;
  final String? image;
  final String description;
  final String category;
  final int? cost;
  final bool inShop;
}

final class ItemCatalog {
  ItemCatalog(List<ItemEntry> entries)
    : byId = {for (final e in entries) e.id: e},
      byName = {for (final e in entries) e.key: e};
  final Map<int, ItemEntry> byId;
  final Map<String, ItemEntry> byName;
  late final shop = byId.values.where((e) => e.inShop).toList()
    ..sort((a, b) => (a.cost ?? 0).compareTo(b.cost ?? 0));
}

final class GuideSection {
  const GuideSection(this.name, this.items, this.note);
  final String name;
  final List<int> items;
  final String note;
}

final class Guide {
  const Guide({
    required this.id,
    required this.hero,
    required this.title,
    required this.note,
    required this.updated,
    required this.favorites,
    required this.sections,
    this.unlocks = const [],
    this.levels = const [],
  });
  final int id;
  final int hero;
  final String title;
  final String note;
  final DateTime? updated;
  final int favorites;
  final List<GuideSection> sections;
  final List<int> unlocks;
  final List<int> levels;
}
