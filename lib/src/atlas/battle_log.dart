import 'package:luma/src/atlas/matches.dart';

/// 先对完整历史取交集，再分页。切换条件和页数不改变战绩概览的样本。
final class BattleLog {
  BattleLog(
    MatchHistory history, {
    int? hero,
    MatchKind? mode,
    Outcome? outcome,
  }) : games = hero == null && mode == null && outcome == null
           ? history.games
           : List.unmodifiable(
               history.games.where(
                 (game) =>
                     (hero == null || game.hero == hero) &&
                     (mode == null || game.kind == mode) &&
                     (outcome == null || game.outcome == outcome),
               ),
             );

  final List<PlayedGame> games;
  late final results = Results.of(games);

  BattlePage page(int number, {int size = 10}) {
    if (size < 1) throw ArgumentError.value(size, 'size');
    final total = games.length;
    final count = total == 0 ? 1 : (total + size - 1) ~/ size;
    final current = number.clamp(1, count);
    final start = (current - 1) * size;
    final end = (start + size).clamp(start, total);
    return BattlePage._(
      current,
      count,
      size,
      total,
      List.unmodifiable(games.getRange(start, end)),
    );
  }
}

final class BattlePage {
  const BattlePage._(
    this.number,
    this.count,
    this.size,
    this.total,
    this.games,
  );
  final int number;
  final int count;
  final int size;
  final int total;
  final List<PlayedGame> games;

  /// 首尾始终可达。零表示省略中间页。
  List<int> get links {
    if (count <= 7) return List.generate(count, (i) => i + 1);
    if (number <= 4) return [1, 2, 3, 4, 5, 0, count];
    if (number >= count - 3) {
      return [1, 0, count - 4, count - 3, count - 2, count - 1, count];
    }
    return [1, 0, number - 1, number, number + 1, 0, count];
  }
}

/// 对局列表的附加列来自当前页的一次批量查询，不阻塞基础记录展示。
final class CombatStats {
  const CombatStats({
    this.damage,
    this.objective,
    this.hit,
    this.missed,
    this.heroHits,
    this.criticalHits,
  });

  final int? damage;
  final int? objective;
  final int? hit;
  final int? missed;
  final int? heroHits;
  final int? criticalHits;

  double? get accuracy {
    if (hit == null || missed == null || hit! < 0 || missed! < 0) return null;
    return _ratio(hit, hit! + missed!);
  }

  double? get headshots => _ratio(criticalHits, heroHits);

  static double? _ratio(int? n, int? total) {
    if (n == null || total == null || n < 0 || total <= 0 || n > total) {
      return null;
    }
    return 100 * n / total;
  }
}

final class PublicProfile {
  const PublicProfile(this.name, {this.avatar});
  final String name;
  final String? avatar;
}

/// 屏蔽服务端缺失的分段，不能把缺少数据当作超越了 0% 的玩家。
final class RankDistribution {
  RankDistribution(Map<int, int> counts) : _counts = Map.unmodifiable(counts);

  final Map<int, int> _counts;

  double? below(int? badge) {
    if (badge == null || !_counts.containsKey(badge)) return null;
    var lower = 0;
    var total = 0;
    for (final row in _counts.entries) {
      if (row.key < badge) lower += row.value;
      total += row.value;
    }
    return total == 0 ? null : 100 * lower / total;
  }
}
