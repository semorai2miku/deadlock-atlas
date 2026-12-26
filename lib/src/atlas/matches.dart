/// Steam 公开个人账号的数字表示。对其他主机、昵称和非玩家类型不做猜测。
abstract final class PlayerId {
  static const _base = 76561197960265728;
  static const _maximum = 0xffffffff;

  static bool valid(int? id) => id != null && id > 0 && id <= _maximum;

  static int? parse(String input) {
    var text = input.trim();
    final url = Uri.tryParse(text);
    if (url != null &&
        (url.isScheme('https') || url.isScheme('http')) &&
        (url.host == 'steamcommunity.com' ||
            url.host == 'www.steamcommunity.com') &&
        url.userInfo.isEmpty) {
      final parts = url.pathSegments.where((part) => part.isNotEmpty).toList();
      if (parts.length != 2 || parts.first != 'profiles') return null;
      text = parts.last;
      if (text.length != 17) return null;
    }
    final steam3 = RegExp(r'^\[U:1:([0-9]{1,10})\]$').firstMatch(text);
    if (steam3 != null) text = steam3[1]!;
    if (!RegExp(r'^[0-9]{1,17}$').hasMatch(text)) return null;
    final value = int.parse(text);
    final id = text.length == 17 ? value - _base : value;
    return valid(id) ? id : null;
  }

  static int steam64(int id) => _base + id;
}

int? parseMatchId(String input) {
  final text = input.trim();
  if (!RegExp(r'^[0-9]{1,19}$').hasMatch(text)) return null;
  final id = int.tryParse(text);
  return id != null && id > 0 ? id : null;
}

/// 只使用个人记分结果。被处罚、未计分和未知的记录都不进入胜率分母。
enum Outcome {
  win('胜利'),
  loss('失败'),
  unscored('未计分'),
  unknown('结果未知');

  const Outcome(this.label);
  final String label;

  static Outcome fromCode(int? code) => switch (code) {
    1 => win,
    2 => loss,
    3 || 4 || 5 => unscored,
    _ => unknown,
  };
}

enum MatchKind {
  ranked('天梯'),
  casual('匹配'),
  brawl('乱斗'),
  custom('私人大厅'),
  bots('人机'),
  other('其他');

  const MatchKind(this.label);
  final String label;
}

final class Performance {
  const Performance({this.kills, this.deaths, this.assists, this.souls});
  final int? kills;
  final int? deaths;
  final int? assists;
  final int? souls;

  String get kda => [kills, deaths, assists].map((v) => v ?? '—').join(' / ');
}

final class PlayedGame {
  const PlayedGame({
    required this.id,
    required this.time,
    required this.hero,
    required this.outcome,
    this.performance = const Performance(),
    this.seconds,
    this.kind = MatchKind.other,
    this.rankDelta,
    this.badge,
  });
  final int id;
  final DateTime time;
  final int hero;
  final Outcome outcome;
  final Performance performance;
  final int? seconds;
  final MatchKind kind;
  final int? rankDelta;
  final int? badge;
  String get mode => kind.label;
}

final class MatchHistory {
  factory MatchHistory(Iterable<PlayedGame> games) {
    final unique = <int, PlayedGame>{};
    for (final game in games) {
      final other = unique[game.id];
      if (other == null ||
          game.time.isAfter(other.time) ||
          (game.time == other.time && other.outcome == Outcome.unknown)) {
        unique[game.id] = game;
      }
    }
    final sorted = unique.values.toList()
      ..sort((a, b) {
        final order = b.time.compareTo(a.time);
        return order == 0 ? b.id.compareTo(a.id) : order;
      });
    return MatchHistory._(List.unmodifiable(sorted));
  }

  MatchHistory._(this.games);
  final List<PlayedGame> games;
  late final recent = List<PlayedGame>.unmodifiable(games.take(20));
  late final overall = Results.of(games);
  late final overallKda = _kda(games);
  late final rankedTrend = List<int>.unmodifiable(
    games
        .where((g) => g.kind == MatchKind.ranked)
        .map((g) => g.badge)
        .whereType<int>()
        .where(PlayerRank.validBadge)
        .take(24)
        .toList()
        .reversed,
  );
  late final _form = Results.of(recent);
  int get scored => _form.scored;
  int get wins => _form.wins;
  int get losses => _form.losses;
  double? get winRate => _form.winRate;
  String get percentage => _form.percentage;

  late final recentHeroes = _group(recent);
  late final allHeroes = _group(games);

  /// 按所有有效对局的击杀、助攻和死亡总数计算，缺少任一项时跳过该局。
  static double? _kda(Iterable<PlayedGame> games) {
    var contributions = 0;
    var deaths = 0;
    var found = false;
    for (final game in games) {
      if (game.outcome != Outcome.win && game.outcome != Outcome.loss) continue;
      final p = game.performance;
      if (p.kills == null || p.deaths == null || p.assists == null) continue;
      contributions += p.kills! + p.assists!;
      deaths += p.deaths!;
      found = true;
    }
    return found ? contributions / (deaths > 0 ? deaths : 1) : null;
  }

  static List<MapEntry<int, Results>> _group(Iterable<PlayedGame> records) {
    final groups = <int, List<PlayedGame>>{};
    for (final game in records) {
      (groups[game.hero] ??= []).add(game);
    }
    final result = groups.entries
        .map((entry) => MapEntry(entry.key, Results.of(entry.value)))
        .toList();
    result.sort((a, b) {
      final count = b.value.total.compareTo(a.value.total);
      return count != 0 ? count : a.key.compareTo(b.key);
    });
    return List.unmodifiable(result);
  }
}

/// 胜率始终按传入样本中胜负明确的场次计算，不在分组后重复截取 20 场。
final class Results {
  const Results(this.total, this.wins, this.losses);

  factory Results.of(List<PlayedGame> records) => Results(
    records.length,
    records.where((g) => g.outcome == Outcome.win).length,
    records.where((g) => g.outcome == Outcome.loss).length,
  );
  final int total;
  final int wins;
  final int losses;
  int get scored => wins + losses;
  double? get winRate => scored == 0 ? null : 100 * wins / scored;

  String get percentage {
    final value = winRate;
    if (value == null) return '—';
    return '${value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1)}%';
  }
}

final class PlayerRank {
  const PlayerRank(this.tier, this.subrank, this.lastPlayed);
  final int tier;
  final int subrank;
  final DateTime? lastPlayed;

  static bool validBadge(int badge) =>
      badge >= 11 && badge <= 116 && badge % 10 >= 1 && badge % 10 <= 6;
  int? get badge => subrank >= 1 && subrank <= 6 && tier >= 1 && tier <= 11
      ? tier * 10 + subrank
      : null;

  static const _numerals = ['', 'I', 'II', 'III', 'IV', 'V', 'VI'];
  static String division(int value) =>
      value > 0 && value < _numerals.length ? _numerals[value] : '';

  static const tiers = [
    '无记录',
    '新人',
    '行者',
    '侍从',
    '近卫',
    '秘士',
    '侍祭',
    '密使',
    '神谕者',
    '幽虚影',
    '凌世君',
    '不朽之星',
  ];
  String get name {
    if (tier <= 0) return '暂无记录';
    final label = tier < tiers.length ? tiers[tier] : '段位 $tier';
    return badge == null ? label : '$label ${division(subrank)}';
  }
}

final class Participant {
  const Participant({
    required this.account,
    required this.hero,
    required this.team,
    required this.performance,
    this.damage,
    this.taken,
    this.healing,
  });
  final int? account;
  final int hero;
  final int team;
  final Performance performance;
  final int? damage;
  final int? taken;
  final int? healing;
}

final class MatchReport {
  const MatchReport({
    required this.id,
    required this.time,
    required this.mode,
    required this.winner,
    required this.seconds,
    required this.players,
  });
  final int id;
  final DateTime time;
  final String mode;
  final int? winner;
  final int? seconds;
  final List<Participant> players;

  List<Participant> team(int side) =>
      players.where((p) => p.team == side).toList();
  int? kills(int side) {
    final members = team(side);
    if (members.isEmpty || members.any((p) => p.performance.kills == null)) {
      return null;
    }
    return members.fold<int>(0, (sum, p) => sum + p.performance.kills!);
  }
}
