import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/leaderboard.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/desk/game_labels.dart';
import 'package:luma/src/desk/profile.dart';
import 'package:luma/src/desk/rank_icon.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

typedef LadderColumns = ({bool compact, bool rankName, bool heroes, bool net});

LadderColumns ladderColumns(double width) => (
  compact: width < 560,
  rankName: width >= 660,
  heroes: width >= 820,
  net: width >= 735,
);

/// 列宽在标题和数据之间共享，避免徽章、整数位数或玩家名长度改变对齐。
class _Cells extends StatelessWidget {
  const _Cells(
    this.columns, {
    required this.place,
    required this.player,
    required this.rank,
    required this.points,
    required this.heroes,
    required this.games,
    required this.results,
    required this.rate,
    required this.net,
    this.arrow = false,
  });
  final LadderColumns columns;
  final Widget place, player, rank, points, heroes, games, results, rate, net;
  final bool arrow;

  @override
  Widget build(BuildContext context) {
    Widget cell(int width, Widget child) => Expanded(
      flex: width,
      child: Center(
        child: FittedBox(fit: BoxFit.scaleDown, child: child),
      ),
    );
    return Row(
      children: [
        SizedBox(width: 46, child: Center(child: place)),
        const SizedBox(width: 8),
        Expanded(flex: 25, child: player),
        cell(columns.rankName ? 16 : 7, rank),
        cell(11, points),
        if (columns.heroes) cell(13, heroes),
        cell(8, games),
        cell(10, results),
        cell(9, rate),
        if (columns.net) cell(7, net),
        SizedBox(
          width: 22,
          child: arrow
              ? Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: context.colors.onSurfaceVariant,
                )
              : null,
        ),
      ],
    );
  }
}

class LadderHeader extends StatelessWidget {
  const LadderHeader(this.columns, this.byHero, {super.key});
  final LadderColumns columns;
  final bool byHero;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
    decoration: BoxDecoration(
      color: context.luma.inset,
      border: Border(bottom: BorderSide(color: context.luma.line, width: .7)),
    ),
    child: DefaultTextStyle.merge(
      style: context.type.bodySmall?.copyWith(
        color: context.colors.onSurfaceVariant,
        fontWeight: FontWeight.w600,
      ),
      child: _Cells(
        columns,
        place: const Text('#'),
        player: Text(context.l10n.player),
        rank: Text(context.l10n.rank),
        points: Text(context.l10n.rankPoints),
        heroes: Text(context.l10n.mostPlayed),
        games: Text(byHero ? context.l10n.heroGames : context.l10n.games),
        results: Text(context.l10n.winLoss),
        rate: Text(context.l10n.winRate),
        net: Text(context.l10n.netWins),
      ),
    ),
  );
}

class LadderPlayerRow extends StatelessWidget {
  const LadderPlayerRow({
    required this.columns,
    required this.entry,
    required this.hero,
    required this.profile,
    required this.region,
    required this.form,
    super.key,
  });
  final LadderColumns columns;
  final LadderEntry entry;
  final int? hero;
  final PublicProfile? profile;
  final LadderRegion? region;
  final LadderForm? form;

  @override
  Widget build(BuildContext context) {
    final me = AtlasScope.of(context).library.linkedAccount == entry.account;
    final result = entry.results(form, hero);
    final rate = result?.percentage ?? '—';
    final differential = result == null ? null : result.wins - result.losses;
    final net = differential == null
        ? '—'
        : differential > 0
        ? '+$differential'
        : '$differential';
    final color = differential == null || differential == 0
        ? null
        : differential > 0
        ? winColor(context)
        : lossColor(context);
    final record = result == null ? '—' : '${result.wins} / ${result.losses}';
    final name = profile?.name ?? 'ID ${entry.account}';
    final favorites = form?.favorites ?? const <int>[];
    final info = [
      if (me) context.l10n.me,
      if (region != null) context.l10n.regionName(region!),
    ].join('  ·  ');
    final player = Tooltip(
      message: '$name  ·  ID ${entry.account}',
      child: Row(
        children: [
          AtlasImage(profile?.avatar, label: name, size: 36, radius: 10),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (info.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    info,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.bodySmall?.copyWith(
                      color: me
                          ? context.colors.primary
                          : context.colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
    final place = _Place(entry.position);
    final rank = Tooltip(
      message: context.l10n.rankName(entry.rank),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          RankIcon(entry.rank, size: 34),
          if (columns.rankName) ...[
            const SizedBox(width: 5),
            Text(
              context.l10n.rankName(entry.rank),
              style: context.type.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
    final points = Tooltip(
      message: entry.progress == null
          ? context.l10n.rankPoints
          : context.l10n.rankProgress(
              amount(entry.progress),
              entry.span == null ? '' : ' / ${amount(entry.span)}',
            ),
      child: Text(
        amount(entry.points),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
    );
    final rateStyle = TextStyle(color: color, fontWeight: FontWeight.w700);
    return Ink(
      decoration: BoxDecoration(
        color: me ? context.luma.selection : null,
        border: Border(
          bottom: BorderSide(
            color: context.luma.line.withValues(alpha: .65),
            width: .7,
          ),
        ),
      ),
      child: InkWell(
        onTap: () => openPlayerHistory(
          context,
          entry.account,
          initialFilter: (hero: hero, mode: MatchKind.ranked),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 10,
            vertical: context.luma.gap * .45 + 4,
          ),
          child: DefaultTextStyle.merge(
            style: context.type.bodyMedium?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            child: columns.compact
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          place,
                          const SizedBox(width: 10),
                          Expanded(child: player),
                          rank,
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 12,
                        runSpacing: 3,
                        children: [
                          Text(
                            context.l10n.rankWithScore(
                              context.l10n.rankName(entry.rank),
                              amount(entry.points),
                            ),
                          ),
                          Text(context.l10n.playedValue(entry.matches)),
                          if (result != null) ...[
                            Text(
                              context.l10n.record(result.wins, result.losses),
                            ),
                            Text(rate, style: rateStyle),
                            Text(context.l10n.netValue(net), style: rateStyle),
                          ],
                        ],
                      ),
                    ],
                  )
                : _Cells(
                    columns,
                    place: place,
                    player: player,
                    rank: rank,
                    points: points,
                    heroes: favorites.isEmpty
                        ? const Text('—')
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final id in favorites)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  child: HeroIcon(id, size: 26),
                                ),
                            ],
                          ),
                    games: Text(amount(entry.matches)),
                    results: Text(record),
                    rate: Text(rate, style: rateStyle),
                    net: Text(net, style: rateStyle),
                    arrow: true,
                  ),
          ),
        ),
      ),
    );
  }
}

class _Place extends StatelessWidget {
  const _Place(this.position);
  final int position;

  @override
  Widget build(BuildContext context) {
    final dark = context.colors.brightness == Brightness.dark;
    final color = switch (position) {
      1 => dark ? const Color(0xFFF8C86B) : const Color(0xFF855505),
      2 => dark ? const Color(0xFFBCD6FF) : const Color(0xFF375E93),
      3 => dark ? const Color(0xFFFFAC84) : const Color(0xFF954F2C),
      _ => null,
    };
    return Container(
      width: 34,
      height: 30,
      decoration: BoxDecoration(
        color: color?.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(9),
      ),
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '$position',
          style: context.type.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: color ?? context.colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
