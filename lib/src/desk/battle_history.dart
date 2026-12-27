import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/deadlock/query.dart';
import 'package:luma/src/desk/battle_filters.dart';
import 'package:luma/src/desk/battle_table.dart';
import 'package:luma/src/desk/hero_results.dart';
import 'package:luma/src/desk/player_header.dart';
import 'package:luma/src/desk/player_widgets.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class BattleHistory extends StatelessWidget {
  const BattleHistory(
    this.account, {
    this.title,
    this.onBack,
    this.onViewed,
    this.initialFilter = noFilters,
    this.accountAction,
    super.key,
  });
  final String? title;
  final VoidCallback? onBack;
  final ValueChanged<int>? onViewed;
  final BattleSelection initialFilter;
  final Widget? accountAction;
  final int account;

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    return QueryView<MatchHistory>(
      query: desk.api.history(account),
      refreshKey: desk.versionOf(account),
      onData: (history) {
        if (history.games.isNotEmpty) onViewed?.call(account);
      },
      fallback: (context, error, retry) => Column(
        children: [
          if (title != null)
            PageHead(title!, back: onBack, trailing: accountAction),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: error == null
                    ? LumaStatus.loading(title: context.l10n.loadingHistory)
                    : LumaStatus.failure(
                        title: messageFor(context, error),
                        retry: retry,
                      ),
              ),
            ),
          ),
        ],
      ),
      builder: (context, data, _) => _HistoryView(
        data: data,
        account: account,
        title: title,
        onBack: onBack,
        initialFilter: initialFilter,
        accountAction: accountAction,
      ),
    );
  }
}

class _HistoryView extends StatefulWidget {
  const _HistoryView({
    required this.data,
    required this.account,
    required this.title,
    required this.onBack,
    required this.initialFilter,
    required this.accountAction,
  });
  final Snapshot<MatchHistory> data;
  final int account;
  final String? title;
  final VoidCallback? onBack;
  final BattleSelection initialFilter;
  final Widget? accountAction;
  @override
  State<_HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends State<_HistoryView> {
  final _scroll = ScrollController();
  late BattleSelection _filter = widget.initialFilter;
  int _size = 10;
  late BattleLog _log;
  late BattlePage _page;

  @override
  void initState() {
    super.initState();
    _select(1);
  }

  @override
  void didUpdateWidget(_HistoryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data.value != widget.data.value) _select(_page.number);
  }

  void _select(int nextPage) {
    _log = BattleLog(widget.data.value, hero: _filter.hero, mode: _filter.mode);
    _page = _log.page(nextPage, size: _size);
  }

  void _setFilter(BattleSelection value) {
    if (value == _filter) return;
    setState(() {
      _filter = value;
      _select(1);
    });
    _toTop();
  }

  void _turn(int index, {int? size}) {
    if (index == _page.number && size == null) return;
    setState(() {
      _size = size ?? _size;
      _page = _log.page(index, size: _size);
    });
    _toTop();
  }

  void _toTop() {
    if (_scroll.hasClients && _scroll.offset != 0) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final account = widget.account;
    final history = widget.data.value;
    final refresh = desk.versionOf(account);
    final empty = history.games.isEmpty;
    final gap = context.luma.gap;
    final historyList = LumaResponsive(
      select: (width) => (
        columns: battleColumns(width),
        inline: width >= 748,
        roomy: width >= 880,
      ),
      builder: (layout) => CustomScrollView(
        key: const Key('history-scroll'),
        controller: _scroll,
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PlayerHeader(
                  account,
                  refresh: refresh,
                  trend: history.rankedTrend,
                  title: widget.title,
                  leading: widget.onBack == null
                      ? null
                      : IconButton(
                          tooltip: context.l10n.backToSearch,
                          onPressed: widget.onBack,
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                  action: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!empty)
                        IconButton(
                          tooltip: context.l10n.mostPlayed,
                          onPressed: () => showHeroResults(context, history),
                          icon: const Icon(Icons.groups_outlined),
                        ),
                      IconButton(
                        tooltip: context.l10n.refreshHistory,
                        onPressed: widget.data.refreshing
                            ? null
                            : () => desk.refreshPlayer(account),
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                      ?widget.accountAction,
                    ],
                  ),
                ),
                SizedBox(height: gap),
                const Divider(),
                if (!empty) ...[
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: gap + 5),
                    child: _Overview(
                      _log.selection,
                      filtered: _filter != noFilters,
                      account: account,
                      inline: layout.inline,
                      roomy: layout.roomy,
                    ),
                  ),
                  Row(
                    children: [
                      Text(
                        context.l10n.recentMatches,
                        style: context.type.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: SyncLine(widget.data),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  BattleFilters(
                    history: history,
                    value: _filter,
                    onChanged: _setFilter,
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
          if (_page.games.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 30),
                child: Column(
                  children: [
                    LumaStatus.empty(
                      title: empty
                          ? context.l10n.noPublicHistory
                          : context.l10n.noFilteredMatches,
                    ),
                    TextButton(
                      onPressed: empty
                          ? () => desk.refreshPlayer(account)
                          : () => _setFilter(noFilters),
                      child: Text(
                        empty
                            ? context.l10n.searchAgain
                            : context.l10n.resetFilters,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            BattleTable(
              api: desk.api,
              account: account,
              page: _page,
              columns: layout.columns,
              refresh: refresh,
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 10)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          // 滚动条覆盖外层留白，表头、走势和对局行都用扣除留白后的宽度排版。
          child: Scrollbar(
            key: const Key('history-scrollbar'),
            controller: _scroll,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context)
                  .copyWith(scrollbars: false),
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 20),
                child: historyList,
              ),
            ),
          ),
        ),
        if (_page.total > 0)
          BattlePager(
            page: _page,
            onPage: _turn,
            onSize: (n) => _turn(1, size: n),
          ),
      ],
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview(
    this.history, {
    required this.filtered,
    required this.account,
    required this.inline,
    required this.roomy,
  });
  final MatchHistory history;
  final bool filtered;
  final int account;
  final bool inline;
  final bool roomy;

  @override
  Widget build(BuildContext context) {
    final overall = history.overall;
    final large = context.type.headlineSmall?.copyWith(
      fontSize: 36,
      letterSpacing: -.7,
      fontWeight: FontWeight.w800,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    Widget metric(String name, String value, String hint) => Tooltip(
      message: hint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name,
            style: context.type.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 3),
          Text(value, style: large),
        ],
      ),
    );
    final totals = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        metric(
          filtered ? context.l10n.winRate : context.l10n.overallWinRate,
          overall.percentage,
          context.l10n.winRateHelp(
            overall.wins,
            overall.losses,
            overall.scored,
          ),
        ),
        SizedBox(width: roomy ? 44 : 30),
        metric(
          filtered ? 'KDA' : context.l10n.overallKda,
          history.overallKda?.toStringAsFixed(2) ?? '—',
          context.l10n.kdaHelp,
        ),
        SizedBox(width: roomy ? 44 : 30),
        metric(
          filtered ? context.l10n.matchCount : context.l10n.knownMatches,
          amount(overall.total),
          context.l10n.countHelp(overall.total - overall.scored),
        ),
      ],
    );
    final strip = history.games.isEmpty
        ? const SizedBox.shrink()
        : FormStrip(history, account: account, stripOnly: true);
    if (!inline) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(fit: BoxFit.scaleDown, child: totals),
          const SizedBox(height: 14),
          strip,
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          flex: 46,
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(fit: BoxFit.scaleDown, child: totals),
          ),
        ),
        const SizedBox(width: 26),
        Expanded(flex: 54, child: strip),
      ],
    );
  }
}
