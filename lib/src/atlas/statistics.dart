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

enum BuildOrder { favorites, newest }

/// 浏览列表只接受近期仍可购买的完整方案，不替作者合并、排序或删减分组。
/// 精确 ID 不受时间与当前英雄选择限制，允许查看旧方案。
List<Guide> recentGuides(
  Iterable<Guide> candidates,
  SampleWindow period,
  BuildOrder order, {
  required ItemCatalog catalog,
  int? exactId,
}) {
  final result = <Guide>[];
  final seen = <int>{};
  for (final guide in candidates) {
    if (exactId != null) {
      if (guide.id == exactId) return [guide];
      continue;
    }
    final updated = guide.updated;
    if (updated == null ||
        updated.isBefore(period.since) ||
        guide.sections
            .expand((s) => s.items)
            .any((id) => catalog.byId[id]?.inShop != true) ||
        !seen.add(guide.id)) {
      continue;
    }
    result.add(guide);
  }
  return result..sort((a, b) {
    if (order == BuildOrder.favorites) {
      final difference = b.favorites.compareTo(a.favorites);
      if (difference != 0) return difference;
    }
    final byDate = b.updated!.compareTo(a.updated!);
    return byDate == 0 ? b.id.compareTo(a.id) : byDate;
  });
}

int? guideId(String input) {
  final value = input.trim().replaceFirst(RegExp(r'^#\s*'), '');
  if (!RegExp(r'^\d{1,10}$').hasMatch(value)) return null;
  final id = int.tryParse(value);
  return id != null && id > 0 && id <= 0xffffffff ? id : null;
}
