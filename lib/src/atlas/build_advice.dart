import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/statistics.dart';

/// 同一套顺序包含解锁和升级。不能先把四次解锁排到前面。
final class SkillPath {
  const SkillPath(this.steps, this.results);
  final List<({int id, int? seconds})> steps;
  final Results results;

  bool fits(Set<int> abilities) =>
      abilities.length == 4 && steps.every((s) => abilities.contains(s.id));

  List<int> get unlocks => steps.map((s) => s.id).toSet().toList();
  List<int> get levels {
    final seen = <int>{};
    return [
      for (final step in steps)
        if (!seen.add(step.id)) step.id,
    ];
  }
}

typedef SkillPriority = ({int skill, Results results, double share});
typedef BuildPick = ({ItemEntry item, EquipmentSample sample, double? usage});

/// 同一版本、模式、段位下的聚合，不能解释成某一局的完整购买记录。
final class BuildAdvice {
  const BuildAdvice._(this.route, this.options, this.paths, this.priority);

  final List<BuildPick> route;
  final List<BuildPick> options;
  final List<SkillPath> paths;
  final List<SkillPriority> priority;

  static const coreUsage = 50;
  static const minimumUsage = 25;
  static const minimumGames = 10;
  static const routeLength = 12;

  factory BuildAdvice({
    required ItemCatalog catalog,
    required HeroEntry? hero,
    required HeroSample? sample,
    required Iterable<EquipmentSample> purchases,
    required Iterable<SkillPath> paths,
    required Map<int, Results> firstMaxed,
  }) {
    final skills = <int>{
      for (final key in hero?.skills ?? const <String>[])
        if (catalog.byName[key] case final skill?) skill.id,
    };
    final relevant = paths.where((p) => p.fits(skills)).take(3).toList();
    // 只把至少点满一项的对局计入分母。各聚合接口的统计时间并不完全一致。
    final maxed = firstMaxed.entries.where((e) => skills.contains(e.key));
    final total = maxed.fold<int>(0, (n, e) => n + e.value.total);
    final priority = [
      for (final entry in maxed)
        if (total > 0)
          (
            skill: entry.key,
            results: entry.value,
            share: 100 * entry.value.total / total,
          ),
    ]..sort((a, b) => b.results.total.compareTo(a.results.total));

    final shop = <BuildPick>[];
    final seen = <int>{};
    for (final row in purchases) {
      final item = catalog.byId[row.item];
      if (item == null ||
          !item.inShop ||
          row.results.total < minimumGames ||
          row.averageBuyTime == null ||
          !seen.add(item.id)) {
        continue;
      }
      final usage = sample == null ? null : row.usage(sample);
      shop.add((item: item, sample: row, usage: usage));
    }
    int byPopularity(BuildPick a, BuildPick b) {
      final count = b.sample.results.total.compareTo(a.sample.results.total);
      return count != 0 ? count : a.item.id.compareTo(b.item.id);
    }

    shop.sort(byPopularity);
    // 暂时没有同口径的总场次时，只显示实际购买场次，不填充虚假的百分比。
    final route =
        shop
            .where((p) => p.usage == null || p.usage! >= minimumUsage)
            .take(routeLength)
            .toList()
          ..sort((a, b) {
            final time = a.sample.averageBuyTime!.compareTo(
              b.sample.averageBuyTime!,
            );
            return time != 0 ? time : byPopularity(a, b);
          });
    final ids = route.map((p) => p.item.id).toSet();
    final others =
        shop
            .where(
              (p) =>
                  !ids.contains(p.item.id) &&
                  (p.usage == null || p.usage! >= 5),
            )
            .toList()
          ..sort((a, b) {
            final rate = (b.sample.results.winRate ?? -1).compareTo(
              a.sample.results.winRate ?? -1,
            );
            return rate != 0 ? rate : byPopularity(a, b);
          });
    return BuildAdvice._(route, others.take(8).toList(), relevant, priority);
  }

  SavedGuide save({
    required int hero,
    required String name,
    required SkillPath? path,
  }) => SavedGuide(
    hero,
    // 本地快照与社区的正数 ID 分开，保存新版本不会覆盖已经编辑的方案。
    -DateTime.now().microsecondsSinceEpoch,
    name,
    '',
    [
      GuideSection('购买顺序', [for (final p in route) p.item.id], ''),
      if (options.isNotEmpty)
        GuideSection('备选装备', [for (final p in options) p.item.id], ''),
    ],
    unlocks: path?.unlocks ?? const [],
    levels: path?.levels ?? const [],
    sequence: path?.steps.map((step) => step.id).toList() ?? const [],
  );
}
