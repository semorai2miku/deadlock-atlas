import 'package:luma/src/atlas/matches.dart';

/// 统计起点包含，终点不包含。未结束的赛季不发送未来时间。
typedef LadderPeriod = ({String label, int start, int? end});

final class LadderFilter {
  const LadderFilter(this.period, {this.hero, this.region, this.page = 1})
    : assert(page > 0);
  final LadderPeriod period;
  final int? hero;
  final LadderRegion? region;
  final int page;
  int get start => (page - 1) * limit + 1;
  static const limit = 100;
  static const minimum = 10;
}

/// 接口没有总人数。多读后一名判断是否还有下一页，只补齐本页的玩家资料。
final class LadderPage {
  LadderPage(List<LadderEntry> players, int start)
    : entries = List.unmodifiable(
        players
            .where(
              (e) =>
                  e.position >= start &&
                  e.position < start + LadderFilter.limit,
            )
            .take(LadderFilter.limit),
      ),
      scanned = 0,
      canContinue = false,
      hasNext = players.any((e) => e.position >= start + LadderFilter.limit);

  LadderPage.regional(
    List<LadderEntry> players, {
    required this.hasNext,
    required this.scanned,
    required this.canContinue,
  }) : entries = List.unmodifiable(players);

  final List<LadderEntry> entries;
  final bool hasNext;
  final int scanned;
  final bool canContinue;
}

/// position 是榜单名次，rank 是游戏段位。用接口直接返回的账号 ID 进入战绩。
final class LadderEntry {
  const LadderEntry({
    required this.position,
    required this.account,
    required this.rank,
    required this.points,
    required this.matches,
    this.progress,
    this.span,
  });
  final int position;
  final int account;
  final PlayerRank rank;
  final int points;
  final int matches;
  final int? progress;
  final int? span;

  LadderEntry withPosition(int number) => LadderEntry(
    position: number,
    account: account,
    rank: rank,
    points: points,
    matches: matches,
    progress: progress,
    span: span,
  );

  /// 胜负汇总与排行榜独立刷新，场次不同不能借用另一批数据的胜率。
  Results? results(LadderForm? form, int? hero) {
    if (form == null) return null;
    final summary = hero == null ? form.total : form.byHero[hero];
    return summary?.total == matches ? summary : null;
  }
}

final class LadderForm {
  LadderForm(Map<int, Results> values) : byHero = Map.unmodifiable(values);
  final Map<int, Results> byHero;
  late final Results total = byHero.values.fold(
    const Results(0, 0, 0),
    (sum, next) => Results(
      sum.total + next.total,
      sum.wins + next.wins,
      sum.losses + next.losses,
    ),
  );
  late final List<int> favorites = _favorites();

  List<int> _favorites() {
    final entries = byHero.entries.toList()
      ..sort((a, b) {
        final count = b.value.total.compareTo(a.value.total);
        return count != 0 ? count : a.key.compareTo(b.key);
      });
    return List.unmodifiable(entries.take(3).map((e) => e.key));
  }
}

enum LadderRegion {
  asia('亚洲'),
  europe('欧洲'),
  northAmerica('北美'),
  southAmerica('南美'),
  oceania('大洋洲'),
  africa('非洲'),
  other('其他');

  const LadderRegion(this.label);
  final String label;
}
