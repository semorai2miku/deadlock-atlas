/// 属性的数值和来源注释已在接口适配层做单位转换与本地化。
typedef PropertyLine = ({String label, String value, String detail});

enum ItemKind {
  standard('普通物品'),
  legendary('传说物品'),
  holiday('圣诞特供'),
  corrupted('异化物品'),
  enhanced('增强物品');

  const ItemKind(this.title);
  final String title;
}

final class WeaponStats {
  const WeaponStats({
    required this.damage,
    required this.cycle,
    required this.pellets,
    required this.burst,
    required this.interval,
    required this.ammo,
    this.spinCycle,
    this.reload,
    this.speed,
    this.falloffStart,
    this.falloffEnd,
    this.critical,
  });
  final double damage;
  final double cycle;
  final double? spinCycle;
  final int pellets;
  final int burst;
  final double interval;
  final int? ammo;
  final double? reload;
  final double? speed;
  final double? falloffStart;
  final double? falloffEnd;
  final double? critical;

  /// 理论持续射击频率，连发时每发都有一段组内间隔。霰弹的弹丸数只影响伤害。
  double get shotsPerSecond => burst / (cycle + interval * burst);
  double get dps => damage * pellets * shotsPerSecond;

  /// 预热武器按最大射速计。命中同一目标只结算一次的武器不能累加弹丸。
  double peakDps({required bool singleHit}) {
    final rate = spinCycle == null ? shotsPerSecond : 1 / spinCycle!;
    return damage * (singleHit ? 1 : pellets) * rate;
  }
}

final class HeroEntry {
  const HeroEntry({
    required this.id,
    required this.name,
    required this.alias,
    required this.icon,
    required this.card,
    required this.skills,
    this.weapon,
    this.complexity,
    this.stats = const [],
    this.growth = const [],
  });
  final int id;
  final String name;
  final String alias;
  final String? icon;
  final String? card;
  final List<String> skills;
  final String? weapon;
  final int? complexity;
  final List<PropertyLine> stats;
  final List<PropertyLine> growth;
}

/// 组合当前接口的名称、拼音和本地双语资料。索引随英雄资料或 WIKI 版次重建。
final class HeroSearch {
  HeroSearch(Map<int, HeroEntry> heroes, Map<int, Set<String>> names) {
    for (final id in {...heroes.keys, ...names.keys}) {
      final entry = heroes[id];
      _keys[id] = {
        if (entry != null) ...[entry.name, entry.alias],
        ...?names[id],
      }.map(_key).where((v) => v.isNotEmpty).toSet().join('\n');
    }
  }

  final _keys = <int, String>{};
  static final _separators = RegExp(r"\band\b|[\s&._'’·-]+");
  static String _key(String name) =>
      name.toLowerCase().replaceAll(_separators, '');

  String? _term;
  String _needle = '';
  bool matches(int id, String term) {
    if (term.isEmpty) return true;
    if (_term != term) {
      _needle = _key(term);
      _term = term;
    }
    if (_needle.isEmpty) return term.trim().isEmpty;
    return (_keys[id] ?? '#$id').contains(_needle);
  }
}

/// 数值与说明按触发条件归组。同一件物品可以同时拥有主动和被动效果。
enum ItemSectionType { innate, passive, active, legacy }

typedef ItemSection = ({
  ItemSectionType type,
  List<PropertyLine> stats,
  List<String> effects,
});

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
    this.active = false,
    this.tier,
    this.kind,
    this.components = const [],
    this.sections = const [],
    this.properties = const {},
    this.enhanced = const [],
    this.corrupted = const [],
    this.skillLevels = const [],
    this.translated = false,
    this.variantOf,
    this.isAbility = false,
  });
  final int id;
  final String key;
  final String name;
  final String? image;
  final String description;
  final String category;
  final int? cost;
  final bool inShop;
  final bool isAbility;
  final bool active;
  final int? tier;
  final ItemKind? kind;
  final String? variantOf;
  final bool translated;
  final List<String> components;
  final List<ItemSection> sections;

  /// 通过游戏属性名匹配百科的数值卡片。相同的中文标签可能对应不同效果。
  final Map<String, PropertyLine> properties;
  List<PropertyLine> get stats => [
    for (final section in sections) ...section.stats,
  ];
  Iterable<String> get effects => sections.expand((s) => s.effects);
  final List<PropertyLine> enhanced;
  final List<PropertyLine> corrupted;
  final List<List<PropertyLine>> skillLevels;

  bool belongsTo(ItemKind group) => switch (group) {
    ItemKind.enhanced => kind != null && enhanced.isNotEmpty,
    ItemKind.corrupted => kind != null && corrupted.isNotEmpty,
    _ => kind == group,
  };
  bool matches(String query) {
    final needle = query.toLowerCase().trim();
    return name.toLowerCase().contains(needle) ||
        key.replaceAll('_', ' ').contains(needle) ||
        sections.any(
          (s) =>
              s.stats.any(
                (line) => line.label.toLowerCase().contains(needle),
              ) ||
              s.effects.any((line) => line.toLowerCase().contains(needle)),
        );
  }
}

final class ItemCatalog {
  ItemCatalog(
    List<ItemEntry> entries, {
    this.weapons = const {},
    this.legacy = false,
  }) : byId = {for (final e in entries) e.id: e},
       byName = {for (final e in entries) e.key: e};

  /// 旧版本地快照缺少触发条件，联网后可原位更新。
  final bool legacy;
  final Map<String, WeaponStats> weapons;
  final Map<int, ItemEntry> byId;
  final Map<String, ItemEntry> byName;
  late final _available = byId.values.where((e) => e.kind != null).toList()
    ..sort((a, b) {
      final byTier = (a.tier ?? 0).compareTo(b.tier ?? 0);
      return byTier != 0 ? byTier : a.name.compareTo(b.name);
    });
  Iterable<ItemEntry> ofKind(ItemKind kind) =>
      _available.where((e) => e.belongsTo(kind));
  late final shop = ofKind(ItemKind.standard).toList();
  Iterable<ItemEntry> upgradesTo(String name) =>
      shop.where((item) => item.components.contains(name));
  Iterable<ItemEntry> variantsOf(String name) =>
      byId.values.where((item) => item.variantOf == name);
}

final class GuideSection {
  const GuideSection(this.name, this.items, this.note, {this.optional = false});
  final bool optional;
  GuideSection withItems(List<int> ids) =>
      GuideSection(name, ids, note, optional: optional);
  final String name;
  final List<int> items;
  final String note;
}

/// 游戏按时间交错记录解锁与强化。cost 为 0 表示解锁。
typedef GuideStep = ({int skill, int cost});

final class Guide {
  const Guide({
    required this.id,
    required this.hero,
    required this.title,
    required this.note,
    required this.updated,
    required this.favorites,
    this.author,
    required this.sections,
    this.unlocks = const [],
    this.levels = const [],
    this.steps = const [],
  });
  final int id;
  final int hero;
  final String title;
  final String note;
  final DateTime? updated;
  final int favorites;
  final int? author;
  final List<GuideSection> sections;
  final List<int> unlocks;
  final List<int> levels;
  final List<GuideStep> steps;
}
