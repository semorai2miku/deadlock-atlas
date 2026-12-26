/// 持久化枚举名，调整展示顺序或新增组件不会改变旧版布局的含义。
enum HomeBlock {
  profile,
  recent,
  leaders,
  saved,
  updates,
  favoriteHeroes,
  quickSearch,
  publicMatches,
}

final class Dashboard {
  const Dashboard.defaults()
    : blocks = const [
        HomeBlock.profile,
        HomeBlock.recent,
        HomeBlock.leaders,
        HomeBlock.saved,
        HomeBlock.updates,
      ],
      wide = const {HomeBlock.profile};

  Dashboard(Iterable<HomeBlock> entries, Iterable<HomeBlock> full)
    : blocks = List.unmodifiable(entries.toSet()),
      wide = Set.unmodifiable(full.where(entries.contains));

  final List<HomeBlock> blocks;
  final Set<HomeBlock> wide;

  Map<String, Object> toJson() => {
    'blocks': blocks.map((e) => e.name).toList(),
    'wide': wide.map((e) => e.name).toList(),
  };

  factory Dashboard.fromJson(Object? data) {
    if (data is! Map || data['blocks'] is! List) {
      return const Dashboard.defaults();
    }
    final names = {for (final entry in HomeBlock.values) entry.name: entry};
    List<HomeBlock> parse(Object? list) => [
      if (list is List)
        for (final value in list)
          if (names[value] case final block?) block,
    ];
    final blocks = parse(data['blocks']);
    if (blocks.isEmpty && (data['blocks'] as List).isNotEmpty) {
      return const Dashboard.defaults();
    }
    return Dashboard(blocks, parse(data['wide']));
  }

  /// 每行最多两个组件，严格按配置顺序放置，整行组件自动换行。
  List<List<HomeBlock>> rows({required bool twoColumns}) {
    final lines = <List<HomeBlock>>[];
    for (final block in blocks) {
      if (twoColumns &&
          !wide.contains(block) &&
          lines.isNotEmpty &&
          lines.last.length == 1 &&
          !wide.contains(lines.last.first)) {
        lines.last.add(block);
      } else {
        lines.add([block]);
      }
    }
    return lines;
  }
}
