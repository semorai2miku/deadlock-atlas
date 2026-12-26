import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/updates.dart';

/// 公开聚合接口按开局时间过滤，不接受客户端构建号。
/// 以官方公告相邻发布时间为边界，向内取整，避免服务端按整小时扩展时跨版本。
final class PatchPeriod {
  PatchPeriod._(this.update, this.next) {
    final start = update.published.millisecondsSinceEpoch;
    minTimestamp = ((start + _hour - 1) ~/ _hour) * 3600;
    final end = next?.millisecondsSinceEpoch;
    // max_unix_timestamp 包含整点本身。下一次更新恰好在整点时也必须排除它。
    maxTimestamp = end == null ? null : ((end - 1) ~/ _hour) * 3600;
  }
  static const int _hour = 3600000;
  final GameUpdate update;
  final DateTime? next;
  late final int minTimestamp;
  late final int? maxTimestamp;
  bool get current => next == null;

  static List<PatchPeriod> from(Iterable<GameUpdate> updates, {DateTime? now}) {
    final clock = (now ?? DateTime.now()).toUtc();
    final unique = {
      for (final u in updates)
        // 只有版本目录定义统计边界，Steam 语言版新闻不能额外切分版本。
        if (!u.link.hasQuery && !u.published.isAfter(clock))
          u.published.toUtc(): u,
    };
    final times = unique.keys.toList()..sort((a, b) => b.compareTo(a));
    final result = <PatchPeriod>[];
    for (final (i, time) in times.indexed) {
      final period = PatchPeriod._(unique[time]!, i == 0 ? null : times[i - 1]);
      final end = period.maxTimestamp;
      if (end == null || end > period.minTimestamp) result.add(period);
    }
    return result;
  }

  bool started(DateTime now) =>
      now.millisecondsSinceEpoch >= minTimestamp * 1000;

  DateTime get start =>
      DateTime.fromMillisecondsSinceEpoch(minTimestamp * 1000, isUtc: true);
  DateTime? get end => maxTimestamp == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(maxTimestamp! * 1000, isUtc: true);
}

/// 双方平均段位的闭区间。全部段位时省略上下限，允许未定级的对局。
final class RankSpan {
  const RankSpan.all() : low = null, high = null;
  RankSpan(int first, int last) : low = first, high = last {
    if (!PlayerRank.validBadge(first) ||
        !PlayerRank.validBadge(last) ||
        first > last) {
      throw ArgumentError('段位区间无效');
    }
  }
  factory RankSpan.tier(int tier) => RankSpan(tier * 10 + 1, tier * 10 + 6);
  final int? low;
  final int? high;
  bool get all => low == null;
  bool covers(int tier) => low == tier * 10 + 1 && high == tier * 10 + 6;

  String get label {
    if (all) return '全部段位';
    final from = low!, to = high!;
    const badge = PlayerRank.badgeName;
    if (from == to) return badge(from);
    if (covers(from ~/ 10)) return PlayerRank.tiers[from ~/ 10];
    if (to == 116 && from % 10 == 1) {
      return '${PlayerRank.tiers[from ~/ 10]}及以上';
    }
    if (from % 10 == 1 && to % 10 == 6) {
      return '${PlayerRank.tiers[from ~/ 10]} – ${PlayerRank.tiers[to ~/ 10]}';
    }
    return '${badge(from)} – ${badge(to)}';
  }
}

enum MetaMode {
  normal('常规 6v6'),
  ranked('天梯'),
  casual('匹配');

  const MetaMode(this.label);
  final String label;
}

final class MetaQuery {
  const MetaQuery(
    this.period, {
    this.ranks = const RankSpan.all(),
    this.mode = MetaMode.normal,
    this.cachedVersions = false,
  });
  final PatchPeriod period;
  final RankSpan ranks;
  final MetaMode mode;
  final bool cachedVersions;
  (int, int?, int?, int?, MetaMode) get key =>
      (period.minTimestamp, period.maxTimestamp, ranks.low, ranks.high, mode);
}
