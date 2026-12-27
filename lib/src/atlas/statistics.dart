import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/matches.dart';

final class HeroSample {
  const HeroSample({
    required this.hero,
    required this.results,
    this.kills,
    this.deaths,
    this.assists,
    this.damage,
    this.souls,
  });
  final int hero;
  final Results results;
  final int? kills;
  final int? deaths;
  final int? assists;
  final int? damage;
  final int? souls;

  double? get kda {
    if (kills == null || deaths == null || assists == null) return null;
    return (kills! + assists!) / (deaths! == 0 ? 1 : deaths!);
  }

  int? _mean(int? value) => value == null || results.total == 0
      ? null
      : (value / results.total).round();
  int? get averageDamage => _mean(damage);
  int? get averageSouls => _mean(souls);
}

final class EquipmentSample {
  const EquipmentSample(
    this.item,
    this.results, {
    this.averageBuyTime,
    this.players,
  });
  final int item;
  final Results results;
  final int? averageBuyTime;
  final int? players;

  /// 两份聚合独立更新，若分子已经大于样本量，暂时不显示比例。
  double? usage(HeroSample selection) {
    final base = selection.results.total;
    if (base <= 0 || results.total > base) return null;
    return results.total * 100 / base;
  }
}

enum HeroOrder { winRate, matches, kda, damage, souls }

List<HeroSample> orderHeroes(Iterable<HeroSample> rows, HeroOrder order) {
  num number(HeroSample h) => switch (order) {
    HeroOrder.winRate => h.results.winRate ?? -1,
    HeroOrder.matches => h.results.total,
    HeroOrder.kda => h.kda ?? -1,
    HeroOrder.damage => h.averageDamage ?? -1,
    HeroOrder.souls => h.averageSouls ?? -1,
  };
  return rows.toList()..sort((a, b) {
    final byValue = number(b).compareTo(number(a));
    if (byValue != 0) return byValue;
    final byCount = b.results.total.compareTo(a.results.total);
    return byCount == 0 ? a.hero.compareTo(b.hero) : byCount;
  });
}

enum BuildOrder { popular, favorites, newest }

/// Counts reference a published guide chosen at match start, never a
/// reconstruction from items. A build ID is only unique within one hero.
final class BuildUse {
  const BuildUse(this.hero, this.id, this.results, this.players);
  final int hero;
  final int id;
  final Results results;
  final int players;

  static int compare(BuildUse a, BuildUse b) {
    final volume = b.results.total.compareTo(a.results.total);
    if (volume != 0) return volume;
    final users = b.players.compareTo(a.players);
    return users != 0 ? users : a.id.compareTo(b.id);
  }
}

/// Count raw rows before removing development entries or retired items.
/// Otherwise one unavailable build could hide every later page.
final class CommunityPage {
  const CommunityPage(this.entries, {required this.hasNext});

  static const size = 100;
  static const batch = 12;
  static const maxBatches = 3;
  static const maxAuthors = size * maxBatches;
  final List<Guide> entries;
  final bool hasNext;
}

/// 浏览列表优先保证整套装备可购买，不替作者合并、排序或删减分组。
/// 精确 ID 不受时间与当前英雄选择限制，允许查看旧方案。
List<Guide> communityGuides(
  Iterable<Guide> candidates,
  BuildOrder order, {
  required ItemCatalog catalog,
  int? exactId,
  int? preferredHero,
  Set<int> skills = const {},
  Map<int, BuildUse> usage = const {},
}) {
  final result = <Guide>[];
  final seen = <(int, int)>{};
  for (final guide in candidates) {
    if (exactId != null) {
      if (guide.id != exactId) continue;
    } else {
      if (guide.sections.isEmpty ||
          guide.sections
              .expand((s) => s.items)
              .any((id) => catalog.byId[id]?.inShop != true)) {
        continue;
      }
      if (skills.isNotEmpty &&
          guide.steps.any(
            (step) =>
                !skills.contains(step.skill) ||
                !const {0, 1, 2, 5}.contains(step.cost),
          )) {
        continue;
      }
      if (order == BuildOrder.popular && usage[guide.id]?.hero != guide.hero) {
        continue;
      }
    }
    if (seen.add((guide.hero, guide.id))) result.add(guide);
  }
  return result..sort((a, b) {
    if (exactId != null) {
      if (a.hero == b.hero) return 0;
      if (a.hero == preferredHero) return -1;
      if (b.hero == preferredHero) return 1;
    } else if (order == BuildOrder.popular) {
      return BuildUse.compare(usage[a.id]!, usage[b.id]!);
    } else if (order == BuildOrder.favorites) {
      final difference = b.favorites.compareTo(a.favorites);
      if (difference != 0) return difference;
    }
    final byDate = (b.updated?.millisecondsSinceEpoch ?? 0).compareTo(
      a.updated?.millisecondsSinceEpoch ?? 0,
    );
    return byDate == 0 ? b.id.compareTo(a.id) : byDate;
  });
}

int? guideId(String input) {
  final value = input.trim().replaceFirst(RegExp(r'^#\s*'), '');
  if (!RegExp(r'^\d{1,10}$').hasMatch(value)) return null;
  final id = int.tryParse(value);
  return id != null && id > 0 && id <= 0xffffffff ? id : null;
}
