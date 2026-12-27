import 'dart:async';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/leaderboard.dart';
import 'package:luma/src/deadlock/query.dart';
import 'package:luma/src/desk/game_labels.dart';
import 'package:luma/src/desk/leaderboard_rows.dart';
import 'package:luma/src/desk/leaderboard_table.dart';
import 'package:luma/src/desk/page_jump.dart';
import 'package:luma/src/desk/paged_viewport.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class LeaderboardPage extends StatefulWidget {
  const LeaderboardPage({super.key});
  @override
  State<LeaderboardPage> createState() => _LeaderboardPageState();
}

class _LeaderboardPageState extends State<LeaderboardPage> {
  final _search = TextEditingController();
  final _scroll = ScrollController(keepScrollOffset: false);
  late final ValueNotifier<int?> _hero;
  int? _lastHero;
  LadderRegion? _region;
  int _revision = 0;
  int _pageNumber = 1;
  int _scanRounds = 1;
  int? _seasonStart;

  @override
  void initState() {
    super.initState();
    _hero = AtlasScope.read(context).rankedHero;
    _lastHero = _hero.value;
    _hero.addListener(_heroChanged);
  }

  @override
  void dispose() {
    _hero.removeListener(_heroChanged);
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _changePage(int number) {
    _top();
    setState(() => _pageNumber = number);
  }

  void _heroChanged() {
    _pageNumber = 1;
    _scanRounds = 1;
    _lastHero = _hero.value ?? _lastHero;
    _top();
  }

  void _top() {
    if (_scroll.hasClients && _scroll.offset > 0) _scroll.jumpTo(0);
  }

  void _refresh() => setState(() => _revision++);

  void _switchTab(AtlasState desk, bool byHero) {
    if (!byHero) {
      _hero.value = null;
      return;
    }
    final id = _lastHero ?? desk.heroes.keys.firstOrNull;
    if (id != null) {
      _hero.value = id;
    } else {
      unawaited(desk.loadHeroes());
      notifyUser(context, context.l10n.loadingHeroes);
    }
  }

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    return QueryView<List<LadderPeriod>>(
      query: desk.api.rankedSeasons(),
      refreshKey: _revision,
      builder: (_, data, reload) {
        final seasons = data.value;
        if (seasons.isEmpty) {
          return Center(
            child: LumaStatus.failure(
              title: context.l10n.noSeasons,
              retry: reload,
            ),
          );
        }
        final period =
            seasons.where((s) => s.start == _seasonStart).firstOrNull ??
            seasons.first;
        return ValueListenableBuilder<int?>(
          valueListenable: _hero,
          builder: (_, hero, _) {
            final filter = LadderFilter(
              period,
              hero: hero,
              page: _pageNumber,
              region: _region,
            );
            return QueryView<LadderPage>(
              query: desk.api.leaderboard(filter, scanRounds: _scanRounds),
              refreshKey: _revision,
              pauseWhenHidden: true,
              fallback: (_, error, retry) =>
                  _page(desk, filter, seasons, retry, error: error),
              builder: (_, snapshot, retry) =>
                  _page(desk, filter, seasons, retry, snapshot: snapshot),
            );
          },
        );
      },
    );
  }

  Widget _page(
    AtlasState desk,
    LadderFilter filter,
    List<LadderPeriod> seasons,
    VoidCallback retry, {
    Snapshot<LadderPage>? snapshot,
    Object? error,
  }) {
    final tall =
        MediaQuery.sizeOf(context).height >=
        MediaQuery.textScalerOf(context).scale(520);
    final busy = snapshot?.refreshing ?? error == null;
    final filters = _filters(desk, filter, seasons, snapshot);
    final rows = snapshot?.value.entries;
    return LumaResponsive(
      select: ladderColumns,
      builder: (columns) {
        // 只固定桌面窗口的标题和筛选，窄窗可滚过筛选区查看整个列表。
        final fixed = !columns.compact && tall;
        final controls = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (columns.compact) ...[_searchBox(), const SizedBox(height: 8)],
            filters,
          ],
        );
        final content = rows == null || rows.isEmpty
            ? _status(
                empty: rows != null && !busy,
                paused: snapshot?.value.canContinue ?? false,
                error: error,
                retry: retry,
              )
            : LadderRows(
                rows,
                filter,
                columns,
                needle: _search.text.trim().toLowerCase(),
                collecting: busy && filter.region != null,
                revision: _revision,
              );
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom == 0
                ? context.luma.gap
                : 0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _heading(busy: busy, compact: columns.compact),
              if (fixed) controls,
              Expanded(
                child: _table(
                  hasNext: snapshot?.value.hasNext ?? false,
                  toolbar: fixed ? null : controls,
                  heading: columns.compact
                      ? null
                      : LadderHeader(columns, filter.hero != null),
                  content: content,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _heading({required bool busy, required bool compact}) => PageHead(
    context.l10n.rankingsTitle,
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!compact) ...[
          SizedBox(width: 238, child: _searchBox()),
          const SizedBox(width: 10),
        ],
        IconButton(
          tooltip: context.l10n.refreshRankings,
          onPressed: busy ? null : _refresh,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
  );

  Widget _searchBox() => TextField(
    key: const Key('ladder-search'),
    controller: _search,
    onChanged: (_) {
      _top();
      setState(() {});
    },
    decoration: InputDecoration(
      isDense: true,
      hintText: context.l10n.searchRanking,
      prefixIcon: const Icon(Icons.search_rounded, size: 20),
      suffixIcon: _search.text.isEmpty
          ? null
          : IconButton(
              tooltip: context.l10n.resetFilters,
              onPressed: () {
                _top();
                setState(_search.clear);
              },
              icon: const Icon(Icons.close_rounded, size: 18),
            ),
    ),
  );

  Widget _table({
    required bool hasNext,
    required Widget? toolbar,
    required Widget? heading,
    required Widget content,
  }) {
    final list = PagedViewport(
      pager: _pager(hasNext),
      builder: (inset) => CustomScrollView(
        key: const Key('ladder-list'),
        controller: _scroll,
        slivers: [
          if (toolbar != null) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: toolbar,
              ),
            ),
            if (heading != null) SliverToBoxAdapter(child: heading),
          ],
          content,
          SliverToBoxAdapter(child: SizedBox(height: inset)),
        ],
      ),
    );
    return LumaPanel(
      padding: EdgeInsets.zero,
      child: Expanded(
        child: Column(
          children: [
            if (toolbar == null && heading != null) heading,
            Expanded(child: list),
          ],
        ),
      ),
    );
  }

  Widget _status({
    required bool empty,
    required bool paused,
    required Object? error,
    required VoidCallback retry,
  }) {
    final Widget status;
    if (error != null) {
      status = LumaStatus.failure(
        title: messageFor(context, error),
        retry: retry,
      );
    } else if (paused) {
      status = LumaStatus.empty(title: context.l10n.rankingsIncomplete);
    } else if (empty) {
      status = _pageNumber == 1
          ? LumaStatus.empty(title: context.l10n.noSeasonPlayers)
          : LumaStatus.empty(title: context.l10n.noRankings);
    } else {
      status = LumaStatus.loading(title: context.l10n.loadingRankings);
    }
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Center(child: status),
    );
  }

  Widget _filters(
    AtlasState desk,
    LadderFilter filter,
    List<LadderPeriod> seasons,
    Snapshot<LadderPage>? data,
  ) {
    final byHero = filter.hero != null;
    final last = data?.value.entries.lastOrNull?.position;
    final area = filter.region == null
        ? context.l10n.worldwide
        : context.l10n.regionName(filter.region!);
    final range = last == null
        ? context.l10n.areaRanking(area)
        : context.l10n.positionRange(area, filter.start, last);
    final collecting = data != null && data.refreshing && filter.region != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              spacing: 5,
              children: [
                for (final mode in [false, true])
                  ChoiceChip(
                    label: Text(
                      mode
                          ? context.l10n.heroRanking
                          : context.l10n.rankedRanking,
                    ),
                    showCheckmark: false,
                    selected: byHero == mode,
                    onSelected: (_) => _switchTab(desk, mode),
                  ),
              ],
            ),
            if (byHero)
              HeroChoice(
                key: const Key('ladder-hero'),
                value: filter.hero,
                ids: desk.heroes.keys.toList(),
                onChanged: (value) => _hero.value = value,
              ),
            LumaSelect<LadderPeriod>(
              key: const Key('ladder-period'),
              value: filter.period,
              options: seasons,
              width: context.isEnglish ? 158 : 132,
              menuWidth: 190,
              label: context.l10n.seasonName,
              optionKey: (period) => ValueKey('ladder-period-${period.start}'),
              onChanged: (period) {
                _top();
                setState(() {
                  _seasonStart = period.start;
                  _pageNumber = 1;
                  _scanRounds = 1;
                });
              },
            ),
            LumaSelect<LadderRegion?>(
              key: const Key('ladder-region'),
              value: _region,
              options: const [
                null,
                LadderRegion.asia,
                LadderRegion.europe,
                LadderRegion.northAmerica,
                LadderRegion.southAmerica,
                LadderRegion.oceania,
                LadderRegion.africa,
              ],
              label: (r) => r == null
                  ? context.l10n.allRegions
                  : context.l10n.regionName(r),
              accent: _region != null,
              optionKey: (r) => ValueKey('ladder-region-${r?.name}'),
              onChanged: (r) {
                _top();
                setState(() {
                  _region = r;
                  _pageNumber = 1;
                  _scanRounds = 1;
                });
              },
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          runSpacing: 4,
          children: [
            Text(range, style: context.type.labelLarge),
            if (collecting)
              Text(
                context.l10n.rankingProgress(
                  amount(data.value.scanned),
                  data.value.entries.length,
                  LadderFilter.limit,
                ),
                style: context.type.bodySmall,
              )
            else if (data != null && data.value.canContinue)
              TextButton.icon(
                onPressed: () => setState(() => _scanRounds++),
                icon: const Icon(Icons.expand_more_rounded),
                label: Text(context.l10n.keepLooking),
              )
            else if (data != null && (data.refreshing || data.failure != null))
              SyncLine(data),
          ],
        ),
        SizedBox(height: context.luma.gap * .6),
      ],
    );
  }

  Widget _pager(bool hasNext) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      PageButton(
        tooltip: context.l10n.firstPage,
        onPressed: _pageNumber > 1 ? () => _changePage(1) : null,
        icon: const Icon(Icons.first_page_rounded),
      ),
      PageButton(
        tooltip: context.l10n.previousPage,
        onPressed: _pageNumber > 1 ? () => _changePage(_pageNumber - 1) : null,
        icon: const Icon(Icons.chevron_left_rounded),
      ),
      PageJump(number: _pageNumber, onPage: _changePage, id: 'ladder-page'),
      PageButton(
        tooltip: context.l10n.nextPage,
        onPressed: hasNext ? () => _changePage(_pageNumber + 1) : null,
        icon: const Icon(Icons.chevron_right_rounded),
      ),
    ],
  );
}
