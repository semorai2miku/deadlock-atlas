import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/dashboard.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/atlas/reports.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/desk/dashboard_editor.dart';
import 'package:luma/src/desk/game_labels.dart';
import 'package:luma/src/desk/guide_details.dart';
import 'package:luma/src/desk/hero_results.dart';
import 'package:luma/src/desk/matches_page.dart';
import 'package:luma/src/desk/meta_filters.dart';
import 'package:luma/src/desk/player_header.dart';
import 'package:luma/src/desk/player_widgets.dart';
import 'package:luma/src/desk/report_page.dart';
import 'package:luma/src/desk/sample_widgets.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/stats_page.dart';
import 'package:luma/src/desk/updates_page.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) => DashboardEditor(
    tile: (block, editing) =>
        _HomeTile(block, editing: editing, key: ValueKey('home-${block.name}')),
  );
}

class _HomeTile extends StatelessWidget {
  const _HomeTile(this.entry, {required this.editing, super.key});
  final bool editing;
  final HomeBlock entry;
  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final linked = desk.library.linkedAccount;
    final editInset = DashboardEditor.titleInset(context, editing);
    Widget panel(Widget content, Section section, {String? title}) => LumaPanel(
      title: title ?? entry.label(context),
      trailing: ConstrainedBox(
        constraints: BoxConstraints(minWidth: editInset),
        child: Opacity(
          opacity: editing ? 0 : 1,
          child: IconButton(
            tooltip: context.l10n.viewMore(title ?? entry.label(context)),
            onPressed: () {
              if (section == Section.guides && desk.library.hasBuilds) {
                desk.showSavedGuides();
              } else if (section == Section.matches) {
                desk.viewPlayer(null);
              } else {
                desk.select(section);
              }
            },
            icon: const Icon(Icons.arrow_forward_rounded, size: 19),
            visualDensity: VisualDensity.compact,
          ),
        ),
      ),
      child: content,
    );

    Widget history(int account, Widget Function(MatchHistory) builder) =>
        QueryView<MatchHistory>(
          query: desk.api.history(account),
          refreshKey: desk.versionOf(account),
          builder: (context, data, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (data.value.games.isEmpty)
                Text(
                  entry == HomeBlock.recent
                      ? context.l10n.noRecentGames
                      : context.l10n.noHeroGames,
                )
              else
                builder(data.value),
              if (data.failure != null) SyncLine(data),
            ],
          ),
        );

    Widget publicMatches() => panel(
      QueryView<List<MatchReport>>(
        query: desk.api.latest(),
        builder: (context, data, _) => data.value.isEmpty
            ? Text(context.l10n.noAvailableMatches)
            : LumaGroup(
                indent: 0,
                children: [
                  for (final match in data.value.take(3))
                    PublicMatchTile(match),
                ],
              ),
      ),
      Section.matches,
      title: context.l10n.latestPublicMatches,
    );

    switch (entry) {
      case HomeBlock.profile:
        if (linked == null) {
          return SizedBox(
            width: double.infinity,
            child: _LinkBanner(editInset),
          );
        }
        Widget overview(Widget child, {bool showRank = false}) => LumaPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsetsDirectional.only(end: editInset),
                child: PlayerHeader(
                  linked,
                  showRank: showRank,
                  refresh: desk.versionOf(linked),
                  action: editInset > 0
                      ? null
                      : Opacity(
                          opacity: editing ? 0 : 1,
                          child: IconButton(
                            tooltip: context.l10n.openMyHistory,
                            onPressed: () => desk.select(Section.profile),
                            icon: const Icon(Icons.arrow_forward_rounded),
                          ),
                        ),
                ),
              ),
              SizedBox(height: context.luma.gap),
              child,
            ],
          ),
        );
        return QueryView<MatchHistory>(
          query: desk.api.history(linked),
          refreshKey: desk.versionOf(linked),
          fallback: (_, error, retry) => overview(
            error == null
                ? const LinearProgressIndicator()
                : LumaStatus.failure(
                    title: messageFor(context, error),
                    retry: retry,
                  ),
          ),
          builder: (_, data, _) => overview(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (data.value.games.isNotEmpty)
                  FormStrip(data.value, account: linked)
                else if (data.failure == null)
                  Row(
                    children: [
                      Expanded(child: Text(context.l10n.noPublicHistory)),
                      IconButton(
                        tooltip: context.l10n.refreshHistory,
                        onPressed: data.refreshing
                            ? null
                            : () => desk.refreshPlayer(linked),
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ],
                  ),
                if (data.failure != null) SyncLine(data),
              ],
            ),
            showRank: data.value.games.isNotEmpty,
          ),
        );
      case HomeBlock.recent:
        if (linked == null &&
            !desk.library.dashboard.blocks.contains(HomeBlock.publicMatches)) {
          return publicMatches();
        }
        return panel(
          linked == null
              ? Text(context.l10n.steamNotLinked)
              : history(
                  linked,
                  (data) => LumaGroup(
                    indent: 0,
                    children: [
                      for (final game in data.recent.take(4))
                        _RecentResult(game, linked),
                    ],
                  ),
                ),
          Section.profile,
        );
      case HomeBlock.favoriteHeroes:
        return panel(
          linked == null
              ? Text(context.l10n.steamNotLinked)
              : history(
                  linked,
                  (data) => LumaGroup(
                    children: [
                      for (final hero in data.allHeroes.take(4))
                        HeroResultTile(
                          hero.key,
                          hero.value,
                          onBuild: () => desk.showBuilds(hero.key),
                        ),
                    ],
                  ),
                ),
          Section.profile,
        );
      case HomeBlock.publicMatches:
        return publicMatches();
      case HomeBlock.leaders:
        return VersionedStats(
          builder: (context, period, _) => panel(
            QueryView<List<HeroSample>>(
              query: desk.api.heroStats(period),
              refreshKey: desk.statistics.revision,
              builder: (context, data, _) {
                final rows = orderHeroes(
                  data.value.where(
                    (r) =>
                        desk.heroes.isEmpty || desk.heroes.containsKey(r.hero),
                  ),
                  HeroOrder.winRate,
                ).take(4);
                return Column(
                  children: [
                    if (rows.isEmpty) Text(context.l10n.noStats),
                    for (final (index, row) in rows.indexed)
                      HeroStanding(
                        row,
                        index: index,
                        onTap: () => openHeroStats(context, row, period),
                      ),
                    if (data.failure != null) SyncLine(data),
                  ],
                );
              },
            ),
            Section.stats,
            title:
                '${context.l10n.heroWinRates} · ${patchDate(period.period)}  ${context.l10n.rankSpan(period.ranks)}${period.mode == MetaMode.normal ? '' : ' · ${context.l10n.statsMode(period.mode)}'}',
          ),
        );
      case HomeBlock.updates:
        return panel(const HomeUpdates(), Section.updates);
      case HomeBlock.saved:
        final saved = [
          for (final entry in desk.library.bookmarks.take(4)) (entry, false),
          for (final entry in desk.library.guides.take(4)) (entry, true),
        ];
        return panel(
          saved.isEmpty
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.noSavedBuilds,
                      style: context.type.titleMedium,
                    ),
                    const SizedBox(height: 18),
                    FilledButton.tonalIcon(
                      onPressed: () => desk.showBuilds(desk.selectedHero),
                      icon: const Icon(Icons.layers_outlined, size: 18),
                      label: Text(context.l10n.browseCommunity),
                    ),
                  ],
                )
              : LumaGroup(
                  indent: 0,
                  children: [
                    for (final (guide, personal) in saved.take(4))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: HeroIcon(guide.hero),
                        title: Text(
                          guide.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(desk.heroName(guide.hero)),
                        trailing: Icon(
                          personal
                              ? Icons.file_copy_outlined
                              : Icons.star_rounded,
                          size: 18,
                        ),
                        onTap: () => pushPage(
                          context,
                          personal
                              ? GuideDetails(guide, personal: true)
                              : OriginalGuide(guide),
                        ),
                      ),
                  ],
                ),
          Section.guides,
        );
      case HomeBlock.quickSearch:
        return panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OutlinedButton.icon(
                onPressed: desk.openSearch,
                icon: const Icon(Icons.search_rounded),
                label: Text(context.l10n.searchPlayerOrMatch),
              ),
              if (desk.library.recent.isNotEmpty) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final id in desk.library.recent.take(6))
                      ActionChip(
                        label: Text('$id'),
                        onPressed: () => desk.viewPlayer(id),
                      ),
                  ],
                ),
              ],
            ],
          ),
          Section.matches,
        );
    }
  }
}

class _LinkBanner extends StatelessWidget {
  const _LinkBanner(this.editInset);

  final double editInset;

  @override
  Widget build(BuildContext context) => ClipRSuperellipse(
    borderRadius: BorderRadius.circular(context.luma.radius),
    child: Stack(
      children: [
        Positioned.fill(
          child: Image.asset(
            'assets/brand/skyline.jpg',
            fit: BoxFit.cover,
            alignment: Alignment.topRight,
          ),
        ),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xE7071C35),
                  Color(0x5F071C35),
                  Color(0x29071C35),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.all(context.luma.padding + 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsetsDirectional.only(end: editInset),
                child: Text(
                  context.l10n.myMatches,
                  style: context.type.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.tonalIcon(
                onPressed: () =>
                    AtlasScope.read(context).select(Section.profile),
                icon: const Icon(Icons.link_rounded),
                label: Text(context.l10n.linkSteam),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _RecentResult extends StatelessWidget {
  const _RecentResult(this.game, this.account);
  final PlayedGame game;
  final int account;

  @override
  Widget build(BuildContext context) {
    final color = switch (game.outcome) {
      Outcome.win => winColor(context),
      Outcome.loss => lossColor(context),
      _ => context.colors.outline,
    };
    return InkWell(
      key: ValueKey('home-match-${game.id}'),
      onTap: () => openReport(context, game.id, account: account),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: Row(
          children: [
            HeroIcon(game.hero, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AtlasScope.of(context).heroName(game.hero),
                    style: context.type.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${context.l10n.matchMode(game.kind)}  ·  ${durationText(game.seconds)}',
                    style: context.type.bodySmall,
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(game.performance.kda, style: context.type.titleSmall),
                Text(
                  context.l10n.outcome(game.outcome),
                  style: context.type.bodySmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
