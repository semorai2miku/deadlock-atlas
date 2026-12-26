import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/dashboard.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/atlas/reports.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/desk/dashboard_editor.dart';
import 'package:luma/src/desk/guides_page.dart';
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
import 'package:material_ui/material_ui.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _editing = false;
  void _edit() => setState(() => _editing = true);

  @override
  Widget build(BuildContext context) {
    final layout = AtlasScope.of(context).library.dashboard;
    return AnimatedSwitcher(
      duration: context.reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 175),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: [
          for (final old in previous)
            ExcludeFocus(child: IgnorePointer(child: old)),
          ?current,
        ],
      ),
      child: _editing
          ? DashboardEditor(
              initial: layout,
              onClose: () => setState(() => _editing = false),
              preview: (block) => _HomeTile(block, preview: true),
            )
          : _normal(context, layout),
    );
  }

  Widget _normal(BuildContext context, Dashboard layout) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHead(
          '首页',
          trailing: Wrap(
            spacing: 6,
            children: [
              IconButton(
                tooltip: '快速搜索  Ctrl K',
                onPressed: AtlasScope.read(context).openSearch,
                icon: const Icon(Icons.search_rounded),
              ),
              TextButton.icon(
                key: const Key('edit-home'),
                onPressed: _edit,
                icon: const Icon(Icons.tune_rounded, size: 20),
                label: const Text('编辑首页'),
              ),
            ],
          ),
        ),
        Expanded(
          child: layout.blocks.isEmpty
              ? Center(
                  child: FilledButton.icon(
                    onPressed: _edit,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('添加首页组件'),
                  ),
                )
              : LumaResponsive(
                  select: (width) => width >= 790,
                  builder: (wide) {
                    final lines = layout.rows(twoColumns: wide);
                    return ListView.builder(
                      key: const Key('dashboard-scroll'),
                      itemCount: lines.length,
                      itemBuilder: (context, index) {
                        final line = lines[index];
                        return Padding(
                          padding: EdgeInsets.only(bottom: context.luma.gap),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final entry in line) ...[
                                if (entry != line.first)
                                  SizedBox(width: context.luma.gap),
                                Expanded(
                                  child: _HomeTile(
                                    entry,
                                    key: ValueKey('home-${entry.name}'),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _HomeTile extends StatelessWidget {
  const _HomeTile(this.entry, {this.preview = false, super.key});
  final bool preview;
  final HomeBlock entry;
  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final linked = desk.library.linkedAccount;
    Widget panel(Widget content, Section section, {String? title}) => preview
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: content,
          )
        : LumaPanel(
            title: title ?? entry.label,
            trailing: IconButton(
              tooltip: '查看更多${title ?? entry.label}',
              onPressed: () {
                if (section == Section.guides &&
                    desk.library.guides.isNotEmpty) {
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
                const Text('暂无公开战绩')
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
            ? const Text('暂时没有可用的对局')
            : LumaGroup(
                indent: 0,
                children: [
                  for (final match in data.value.take(3))
                    PublicMatchTile(match),
                ],
              ),
      ),
      Section.matches,
      title: '近期公开对局',
    );

    switch (entry) {
      case HomeBlock.profile:
        if (linked == null) return const _LinkBanner();
        if (preview) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PlayerHeader(linked, refresh: desk.versionOf(linked)),
                const SizedBox(height: 10),
                history(
                  linked,
                  (data) => FormStrip(data, account: linked, stripOnly: true),
                ),
              ],
            ),
          );
        }
        return LumaPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PlayerHeader(
                linked,
                refresh: desk.versionOf(linked),
                action: IconButton(
                  tooltip: '打开我的战绩',
                  onPressed: () => desk.select(Section.profile),
                  icon: const Icon(Icons.arrow_forward_rounded),
                ),
              ),
              SizedBox(height: context.luma.gap),
              history(linked, (data) => FormStrip(data, account: linked)),
            ],
          ),
        );
      case HomeBlock.recent:
        if (linked == null &&
            !desk.library.dashboard.blocks.contains(HomeBlock.publicMatches)) {
          return publicMatches();
        }
        return panel(
          linked == null
              ? const Text('关联后展示你的最近对局。')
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
              ? const Text('关联后展示你的常用英雄。')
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
                    if (rows.isEmpty) const Text('暂无统计'),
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
                '英雄胜率 · ${patchDate(period.period)}  ${period.ranks.label}${period.mode == MetaMode.normal ? '' : ' · ${period.mode.label}'}',
          ),
        );
      case HomeBlock.updates:
        return panel(const HomeUpdates(), Section.updates);
      case HomeBlock.saved:
        final saved = desk.library.guides;
        return panel(
          saved.isEmpty
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('还没有收藏的出装', style: context.type.titleMedium),
                    const SizedBox(height: 8),
                    Text(
                      '保存一份社区方案，随时调整购买顺序和备注。',
                      style: context.type.bodyMedium,
                    ),
                    const SizedBox(height: 18),
                    FilledButton.tonalIcon(
                      onPressed: () => desk.showBuilds(desk.selectedHero),
                      icon: const Icon(Icons.layers_outlined, size: 18),
                      label: const Text('浏览社区出装'),
                    ),
                  ],
                )
              : LumaGroup(
                  indent: 0,
                  children: [
                    for (final guide in saved.take(4))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: HeroIcon(guide.hero),
                        title: Text(
                          guide.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(desk.heroName(guide.hero)),
                        onTap: () => pushPage(
                          context,
                          GuideDetails(guide, personal: true),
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
                label: const Text('查找玩家或对局'),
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
  const _LinkBanner();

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
              Text(
                '查看你的近期表现',
                style: context.type.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                '关联 Steam 后，在这里查看战绩、段位与胜率。',
                style: TextStyle(color: Color(0xFFE0ECFF)),
              ),
              const SizedBox(height: 20),
              FilledButton.tonalIcon(
                onPressed: () =>
                    AtlasScope.read(context).select(Section.profile),
                icon: const Icon(Icons.link_rounded),
                label: const Text('关联 Steam'),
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
                    '${game.kind.label}  ·  ${durationText(game.seconds)}',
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
                  game.outcome.label,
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
