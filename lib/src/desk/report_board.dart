import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/reports.dart';
import 'package:luma/src/desk/game_labels.dart';
import 'package:luma/src/desk/profile.dart';
import 'package:luma/src/desk/rank_icon.dart';
import 'package:luma/src/desk/report_widgets.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class MatchBoard extends StatelessWidget {
  const MatchBoard(this.data, this.inspect, {super.key});
  final ReportData data;
  final ValueChanged<Participant> inspect;

  @override
  Widget build(BuildContext context) {
    final match = data.match;
    if (match.players.isEmpty) {
      return ReportEmpty(context.l10n.playersUnavailable);
    }
    if ((match.kind == MatchKind.casual || match.kind == MatchKind.brawl) &&
        match.accounts.isNotEmpty &&
        match.accounts.length <= 24) {
      return QueryView<Map<int, PlayerRank>>(
        query: AtlasScope.of(context).api.participantRanks(match.accounts),
        builder: (context, ranks, _) => _board(context, ranks.value),
        fallback: (context, _, _) => _board(context, const {}),
      );
    }
    return _board(context, const {});
  }

  Widget _board(BuildContext context, Map<int, PlayerRank> recentRanks) {
    final match = data.match;
    return ListView(
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        if (!match.complete)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              context.l10n.playersMissing,
              style: context.type.bodySmall,
            ),
          ),
        for (final side in [0, 1, -1])
          if (match.team(side).isNotEmpty)
            Padding(
              padding: EdgeInsets.only(bottom: context.luma.gap),
              child: _TeamTable(data, side, inspect, recentRanks),
            ),
      ],
    );
  }
}

class _TeamTable extends StatelessWidget {
  const _TeamTable(this.data, this.side, this.inspect, this.recentRanks);
  final Map<int, PlayerRank> recentRanks;
  final ReportData data;
  final int side;
  final ValueChanged<Participant> inspect;

  @override
  Widget build(BuildContext context) {
    final match = data.match;
    final players = match.team(side);
    final won = match.winner == side;
    return LumaPanel(
      padding: const EdgeInsets.fromLTRB(9, 10, 9, 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(9, 0, 9, 9),
            child: Wrap(
              spacing: 16,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TeamLabel(side),
                if (match.winner != null && side >= 0)
                  Text(
                    won ? context.l10n.victory : context.l10n.defeat,
                    style: context.type.titleSmall?.copyWith(
                      color: won ? winColor(context) : lossColor(context),
                    ),
                  ),
                Text(
                  context.l10n.teamKills(amount(match.kills(side))),
                  style: context.type.bodyMedium,
                ),
                Text(
                  context.l10n.teamSouls(
                    amount(match.total(side, (p) => p.performance.souls)),
                  ),
                  style: context.type.bodyMedium,
                ),
                Text(
                  context.l10n.teamDamage(
                    amount(match.total(side, (p) => p.damage)),
                  ),
                  style: context.type.bodyMedium,
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          LayoutBuilder(
            builder: (context, limits) {
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final rankWidth = (50 * scale).clamp(40.0, 82.0);
              final width = (limits.maxWidth - rankWidth) / scale;
              final columns = _columns(context, width, match);
              final cells = columns.fold(0.0, (sum, c) => sum + c.width);
              // 姓名区域不随大窗口无限延伸，空白和数值都属于本场明细。
              final nameWidth = ((width - cells) * scale - 40).clamp(
                0.0,
                230 * scale,
              );
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 7, bottom: 5),
                    child: Row(
                      children: [
                        SizedBox(
                          width: nameWidth,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 9),
                            child: Text(
                              context.l10n.playerHero,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.type.bodySmall,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: rankWidth,
                          child: Text(
                            context.l10n.rank,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            style: context.type.bodySmall,
                          ),
                        ),
                        const Spacer(),
                        for (final column in columns) _Cell(column: column),
                        const SizedBox(width: 40),
                      ],
                    ),
                  ),
                  for (final player in players)
                    _BoardLine(
                      data,
                      player,
                      columns,
                      inspect,
                      nameWidth,
                      rankWidth,
                      recentRanks[player.account],
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

typedef _Column = ({
  String label,
  double width,
  String Function(Participant) read,
});

/// 优先保留玩家、战绩和查看装备入口。窄窗口的其余数据在个人明细中显示。
List<_Column> _columns(
  BuildContext context,
  double width,
  MatchReport match,
) => [
  if (width >= 210)
    (
      label: 'K / D / A',
      width: width < 340 ? 80.0 : 100.0,
      read: (p) => p.performance.kda,
    ),
  if (width >= 1040)
    (
      label: context.l10n.participation,
      width: 68.0,
      read: (p) => percentText(match.participation(p)),
    ),
  if (width >= 362)
    (
      label: context.l10n.netWorth,
      width: 78.0,
      read: (p) => amount(p.performance.souls),
    ),
  if (width >= 1100)
    (
      label: context.l10n.soulsPerMin,
      width: 80.0,
      read: (p) => amount(match.soulsPerMinute(p)),
    ),
  if (width >= 444)
    (
      label: context.l10n.playerDamage,
      width: 83.0,
      read: (p) => amount(p.damage),
    ),
  if (width >= 540)
    (
      label: context.l10n.objectDamage,
      width: 81.0,
      read: (p) => amount(p.combat.objective),
    ),
  if (width >= 633)
    (label: context.l10n.taken, width: 79.0, read: (p) => amount(p.taken)),
  if (width >= 715)
    (label: context.l10n.healing, width: 76.0, read: (p) => amount(p.healing)),
  if (width >= 820)
    (
      label: context.l10n.lastHitsDenies,
      width: 96.0,
      read: (p) => '${p.lastHits ?? '—'} / ${p.denies ?? '—'}',
    ),
  if (width >= 900)
    (
      label: context.l10n.accuracy,
      width: 68.0,
      read: (p) => percentText(p.combat.accuracy),
    ),
  if (width >= 980)
    (
      label: context.l10n.headshot,
      width: 68.0,
      read: (p) => percentText(p.combat.headshots),
    ),
];

class _Cell extends StatelessWidget {
  const _Cell({required this.column, this.player});
  final _Column column;
  final Participant? player;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return SizedBox(
      width: column.width * scale,
      child: Text(
        player == null ? column.label : column.read(player!),
        textAlign: TextAlign.end,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: player == null
            ? context.type.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              )
            : context.type.bodyMedium?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
      ),
    );
  }
}

class _BoardLine extends StatelessWidget {
  const _BoardLine(
    this.data,
    this.player,
    this.columns,
    this.inspect,
    this.nameWidth,
    this.rankWidth,
    this.recentRank,
  );
  final double nameWidth;
  final double rankWidth;
  final PlayerRank? recentRank;
  final ReportData data;
  final Participant player;
  final List<_Column> columns;
  final ValueChanged<Participant> inspect;

  @override
  Widget build(BuildContext context) {
    final account = player.account;
    final active = data.highlighted(player);
    final index = data.match.players.indexOf(player);
    final radius = BorderRadius.circular(10);
    final height = MediaQuery.textScalerOf(context)
        .scale(50)
        .clamp(48.0, 160.0);
    return Material(
      borderRadius: radius,
      color: active ? context.luma.selection : Colors.transparent,
      child: SizedBox(
        height: height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: nameWidth,
              child: InkWell(
                key: account == null
                    ? null
                    : ValueKey('report-player-$account'),
                onTap: account == null
                    ? () => inspect(player)
                    : () => openPlayerHistory(context, account),
                borderRadius: radius,
                child: Padding(
                  padding: const EdgeInsets.only(left: 9),
                  child: ParticipantTitle(data, player, link: account != null),
                ),
              ),
            ),
            Expanded(
              child: Tooltip(
                message: context.l10n.playerDataTooltip(
                  data.name(context, player),
                ),
                child: InkWell(
                  key: ValueKey('report-inspect-$index'),
                  onTap: () => inspect(player),
                  borderRadius: radius,
                  child: Row(
                    children: [
                      SizedBox(
                        key: ValueKey('report-rank-$index'),
                        width: rankWidth,
                        child: Center(
                          child: _RankBadge(player.entryRank, recentRank),
                        ),
                      ),
                      const Spacer(),
                      for (final column in columns)
                        _Cell(column: column, player: player),
                      SizedBox(
                        width: 40,
                        child: Icon(
                          Icons.inventory_2_outlined,
                          size: 17,
                          color: active
                              ? context.colors.primary
                              : context.colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RankBadge extends StatelessWidget {
  const _RankBadge(this.entry, this.recent);
  final PlayerRank? entry;
  final PlayerRank? recent;

  @override
  Widget build(BuildContext context) {
    final rank = entry ?? recent;
    if (rank == null) {
      return Text(
        '—',
        style: context.type.bodySmall,
        semanticsLabel: context.l10n.rankMissing,
      );
    }
    final source = entry == null
        ? context.l10n.recentRanked
        : context.l10n.entryRank;
    final name = rank.tier == 0
        ? context.l10n.unranked
        : context.l10n.rankName(rank);
    return Tooltip(message: '$source · $name', child: RankIcon(rank, size: 34));
  }
}
