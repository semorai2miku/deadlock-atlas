import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/matches.dart';

/// 用 UTC 自然日对齐各项聚合的起点，同一天内可以复用同一个缓存。
final class SampleWindow {
  SampleWindow({this.days = 7, DateTime? now}) {
    if (days < 1 || days > 365) throw RangeError.range(days, 1, 365);
    final today = (now ?? DateTime.now()).toUtc();
    since = DateTime.utc(today.year, today.month, today.day - days + 1);
  }

  final int days;
  late final DateTime since;
  int get timestamp => since.millisecondsSinceEpoch ~/ 1000;
}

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

enum BuildOrder { popular, newest, favorites }

/// 样本按出装 ID 聚合。使用历史版本的对局也可能计入，不能当成某次修改后的精确胜率。
typedef RankedGuide = ({Guide guide, Results? sample});

List<RankedGuide> recentGuides(
  Iterable<Guide> candidates,
  Map<int, Results> usage,
  SampleWindow period,
  BuildOrder order, {
  ItemCatalog? catalog,
}) {
  final result = <RankedGuide>[];
  final seen = <int>{};
  for (final guide in candidates) {
    final updated = guide.updated;
    if (updated == null ||
        updated.isBefore(period.since) ||
        !seen.add(guide.id)) {
      continue;
    }
    if (catalog != null &&
        !guide.sections
            .expand((s) => s.items)
            .any((id) => catalog.byId[id]?.inShop == true)) {
      continue;
    }
    result.add((guide: guide, sample: usage[guide.id]));
  }
  int score(RankedGuide row) => switch (order) {
    BuildOrder.popular => row.sample?.total ?? -1,
    BuildOrder.newest => row.guide.updated!.millisecondsSinceEpoch,
    BuildOrder.favorites => row.guide.favorites,
  };
  return result..sort((a, b) {
    final difference = score(b).compareTo(score(a));
    if (difference != 0) return difference;
    final byDate = b.guide.updated!.compareTo(a.guide.updated!);
    return byDate == 0 ? b.guide.id.compareTo(a.guide.id) : byDate;
  });
}
