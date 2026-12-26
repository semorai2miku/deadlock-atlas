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
    this.mode = '',
  });
  final int id;
  final DateTime time;
  final int hero;
  final Outcome outcome;
  final Performance performance;
  final int? seconds;
  final String mode;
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
  late final wins = recent.where((g) => g.outcome == Outcome.win).length;
  late final losses = recent.where((g) => g.outcome == Outcome.loss).length;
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
    return subrank > 0 ? '$label $subrank' : label;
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
