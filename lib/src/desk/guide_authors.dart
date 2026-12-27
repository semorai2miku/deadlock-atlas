import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/desk/game_labels.dart';
import 'package:luma/src/desk/profile.dart';
import 'package:luma/src/desk/rank_icon.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

typedef GuideCredit = ({String? name, PlayerRank? rank});

/// Fetch names and ranks in parallel across the whole page. Neither request
/// should hide a usable build or attach another player's badge by row index.
class GuideAuthors extends StatelessWidget {
  const GuideAuthors(
    this.accounts, {
    required this.builder,
    this.revision = 0,
    super.key,
  });
  final Set<int> accounts;
  final int revision;
  final Widget Function(Map<int, GuideCredit> credits) builder;

  @override
  Widget build(BuildContext context) {
    if (accounts.isEmpty) return builder(const {});
    final api = AtlasScope.of(context).api;
    Widget names(Map<int, PlayerRank> ranks) {
      Widget show(Map<int, PublicProfile> profiles) => builder({
        for (final id in accounts)
          id: (name: profiles[id]?.name, rank: ranks[id]),
      });
      return QueryView<Map<int, PublicProfile>>(
        query: api.buildAuthors(accounts),
        refreshKey: revision,
        builder: (_, data, _) => show(data.value),
        fallback: (_, _, _) => show(const {}),
      );
    }

    return QueryView<Map<int, PlayerRank>>(
      query: api.authorRanks(accounts),
      refreshKey: revision,
      builder: (_, data, _) => names(data.value),
      fallback: (_, _, _) => names(const {}),
    );
  }
}

class GuideByline extends StatelessWidget {
  const GuideByline(this.hero, this.account, this.credit, {super.key});
  final int hero;
  final int account;
  final GuideCredit? credit;

  @override
  Widget build(BuildContext context) {
    final author = credit?.name;
    final name = author == null || author.isEmpty ? '#$account' : author;
    final rank = credit?.rank;
    final rankLabel = rank != null
        ? context.l10n.rankName(rank)
        : context.l10n.rankMissing;
    return Tooltip(
      message: '${context.l10n.guideCredit(name)}\n$rankLabel',
      child: InkWell(
        key: ValueKey('guide-author-$account'),
        borderRadius: BorderRadius.circular(6),
        onTap: () => openPlayerHistory(
          context,
          account,
          initialFilter: (hero: hero, mode: null),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              flex: 3,
              child: Text(
                name,
                style: context.type.labelMedium?.copyWith(
                  color: context.colors.primary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            if (rank != null)
              RankIcon(rank, size: 24)
            else
              Icon(
                Icons.military_tech_outlined,
                size: 22,
                color: context.colors.outline,
              ),
            const SizedBox(width: 4),
            Flexible(
              flex: 2,
              child: Text(
                rank != null ? rankLabel : '—',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.type.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
