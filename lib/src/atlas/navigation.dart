enum Section {
  home,
  profile,
  matches,
  stats,
  leaderboard,
  catalog,
  guides,
  updates,
  settings,
  about,
}

/// Only the middle shortcuts are editable. Home and More are structural
/// destinations, so neither can disappear on upgrade or after a bad write.
final class BottomLayout {
  const BottomLayout.defaults()
    : shortcuts = const [Section.profile, Section.matches, Section.stats];

  BottomLayout._(Iterable<Section> items)
    : shortcuts = List.unmodifiable(items);

  factory BottomLayout.fromJson(Object? raw) {
    if (raw is! List) return const BottomLayout.defaults();
    final known = Section.values.asNameMap();
    final items = <Section>{};
    for (final name in raw) {
      final section = known[name];
      if (section == null || section == Section.home) continue;
      items.add(section);
      if (items.length == maximum) break;
    }
    return items.isEmpty
        ? const BottomLayout.defaults()
        : BottomLayout._(items);
  }

  static const maximum = 3;
  final List<Section> shortcuts;
  bool get canAdd => shortcuts.length < maximum;
  bool get canRemove => shortcuts.length > 1;
  List<Section> get pages => [Section.home, ...shortcuts];
  Iterable<Section> get others => Section.values.where(
    (section) => section != Section.home && !shortcuts.contains(section),
  );

  BottomLayout add(Section item) => canAdd && others.contains(item)
      ? BottomLayout._([...shortcuts, item])
      : this;

  BottomLayout remove(Section item) => canRemove && shortcuts.contains(item)
      ? BottomLayout._(shortcuts.where((page) => page != item))
      : this;

  /// Dropping a shortcut onto another swaps them. An unpinned page replaces
  /// only the target, returning the old shortcut to More.
  BottomLayout place(Section item, int slot) {
    if (item == Section.home || slot < 0 || slot >= shortcuts.length) {
      return this;
    }
    final source = shortcuts.indexOf(item);
    if (source == slot) return this;
    final result = shortcuts.toList();
    if (source >= 0) result[source] = shortcuts[slot];
    result[slot] = item;
    return BottomLayout._(result);
  }

  List<String> toJson() => [for (final page in shortcuts) page.name];
}
