import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/matches.dart';

/// 同一时刻发生多次购买或强化时保留服务端顺序。
final class ItemChange {
  const ItemChange({
    required this.id,
    required this.time,
    this.removed,
    this.upgrade,
    this.imbued,
  });
  final int id;
  final int time;
  final int? removed;
  final int? upgrade;
  final int? imbued;
}

typedef PlayerSample = ({int? souls, int? damage});
typedef TeamValues = ({int first, int second});
typedef TeamSample = ({int time, TeamValues values});
typedef Defeat = ({int time, int? killerSlot, int? duration});
typedef Objective = ({int time, int? owner, String name});
typedef MidBoss = ({int time, int? killer, int? claimed});

final class Participant {
  const Participant({
    required this.account,
    required this.hero,
    required this.team,
    required this.performance,
    this.slot,
    this.level,
    this.entryRank,
    this.combat = const CombatStats(),
    this.taken,
    this.healing,
    this.teamHealing,
    this.shielding,
    this.mitigated,
    this.lastHits,
    this.denies,
    this.bulletKills,
    this.abilityKills,
    this.meleeKills,
    this.items = const [],
    this.defeats = const [],
    this.samples = const {},
  });
  final int? account;
  final int hero;
  final int team;
  final int? slot;
  final int? level;
  final PlayerRank? entryRank;
  final Performance performance;
  final CombatStats combat;
  int? get damage => combat.damage;
  final int? taken;
  final int? healing;
  final int? teamHealing;
  final int? shielding;
  final int? mitigated;
  final int? lastHits;
  final int? denies;
  final int? bulletKills;
  final int? abilityKills;
  final int? meleeKills;
  final List<ItemChange> items;
  final List<Defeat> defeats;
  final Map<int, PlayerSample> samples;
}

enum TrendMetric {
  economy('经济'),
  damage('玩家伤害');

  const TrendMetric(this.label);
  final String label;
  int? read(PlayerSample? sample) => switch (this) {
    economy => sample?.souls,
    damage => sample?.damage,
  };
}

final class MatchReport {
  MatchReport({
    required this.id,
    required this.time,
    required this.kind,
    required this.winner,
    required this.seconds,
    required this.players,
    this.rounds,
    this.objectives = const [],
    this.midBosses = const [],
  });
  final int id;
  final DateTime time;
  final MatchKind kind;
  String get mode => kind.label;
  final int? winner;
  final int? seconds;
  final List<Participant> players;
  late final accounts = players.map((p) => p.account).whereType<int>().toSet();
  final TeamValues? rounds;
  final List<Objective> objectives;
  final List<MidBoss> midBosses;

  List<Participant> team(int side) =>
      players.where((p) => p.team == side).toList(growable: false);

  Participant? bySlot(int? slot) =>
      slot == null ? null : players.where((p) => p.slot == slot).firstOrNull;

  int get _expected => kind == MatchKind.brawl ? 4 : 6;
  late final complete =
      players.length == 2 * _expected &&
      team(0).length == _expected &&
      team(1).length == _expected;

  int? kills(int side) => total(side, (p) => p.performance.kills);

  double? participation(Participant player) {
    final k = player.performance.kills;
    final a = player.performance.assists;
    final teamKills = kills(player.team);
    if (k == null ||
        a == null ||
        k < 0 ||
        a < 0 ||
        teamKills == null ||
        teamKills <= 0 ||
        k + a > teamKills) {
      return null;
    }
    return 100 * (k + a) / teamKills;
  }

  int? soulsPerMinute(Participant player) {
    final souls = player.performance.souls;
    final duration = seconds;
    return souls == null || duration == null || duration <= 0
        ? null
        : (60 * souls / duration).round();
  }

  /// 缺少一位玩家的值时不把已知小计当作队伍总量。
  int? total(int side, int? Function(Participant) read) {
    final members = team(side);
    if (members.isEmpty ||
        (kind != MatchKind.other && members.length != _expected)) {
      return null;
    }
    var sum = 0;
    for (final player in members) {
      final value = read(player);
      if (value == null) return null;
      sum += value;
    }
    return sum;
  }

  /// 常规局的采样间隔会变化。仅在双方所有参赛者都有该时刻的值时比较。
  List<TeamSample> trend(TrendMetric metric) {
    if (!complete) return const [];
    final times = players.first.samples.keys.toList()..sort();
    final result = <TeamSample>[];
    for (final t in times) {
      int? value(Participant player) => metric.read(player.samples[t]);
      final first = total(0, value);
      final second = total(1, value);
      if (first != null && second != null) {
        result.add((time: t, values: (first: first, second: second)));
      }
    }
    return result;
  }
}
