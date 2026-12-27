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
    this.onChangeAccount,
    super.key,
  });
  final String? title;
  final VoidCallback? onBack;
  final ValueChanged<int>? onViewed;
  final BattleSelection initialFilter;
  final Widget? accountAction;
  final VoidCallback? onChangeAccount;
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
      fallback: (context, error, retry) => _unavailable(
        context,
        error: error,
        loading: error == null,
        retry: retry,
      ),
      builder: (context, data, _) {
        if (data.value.games.isEmpty) {
          return _unavailable(
            context,
            error: data.failure,
            loading: data.refreshing,
            retry: () => desk.refreshPlayer(account),
          );
        }
        return _HistoryView(
          data: data,
          account: account,
          title: title,
          onBack: onBack,
          initialFilter: initialFilter,
          accountAction: accountAction,
        );
      },
    );
  }

  // 空列表只说明暂无公开记录。保留可核对的 Steam 身份，不查询段位或展示零胜率。
  Widget _unavailable(
    BuildContext context, {
    required Object? error,
    required bool loading,
    required VoidCallback retry,
  }) {
    final strings = context.l10n;
    final colors = context.colors;
    return CustomScrollView(
      key: const Key('player-history-status'),
      slivers: [
        SliverToBoxAdapter(
          child: PlayerHeader(
            account,
            title: title,
            showRank: false,
            refresh: AtlasScope.read(context).versionOf(account),
            leading: onBack == null
                ? null
                : IconButton(
                    tooltip: strings.backToSearch,
                    onPressed: onBack,
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
            action: accountAction,
          ),
        ),
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: loading
                  ? LumaStatus.loading(title: strings.loadingHistory)
                  : error != null
                  ? LumaStatus.failure(
                      title: messageFor(context, error),
                      retry: retry,
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 34,
                          backgroundColor: colors.primaryContainer,
                          child: Icon(
                            Icons.sports_esports_outlined,
                            size: 34,
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          strings.noPublicHistory,
                          textAlign: TextAlign.center,
                          style: context.type.titleLarge,
                        ),
                        if (onChangeAccount != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            strings.emptySteamHistory,
                            textAlign: TextAlign.center,
                            style: context.type.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: retry,
                              icon: const Icon(Icons.refresh_rounded),
                              label: Text(strings.refreshHistory),
                            ),
                            if (onChangeAccount != null)
                              OutlinedButton.icon(
                                onPressed: onChangeAccount,
                                icon: const Icon(Icons.switch_account_outlined),
                                label: Text(strings.changeAccount),
                              ),
                          ],
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ],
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
    final gap = context.luma.gap;
    Widget filters({bool showReset = true}) => BattleFilters(
      history: history,
      value: _filter,
      onChanged: _setFilter,
      showReset: showReset,
    );
    Widget list(BattleDensity density) {
      final short =
          density == BattleDensity.short || density == BattleDensity.tight;
      final normal = density == BattleDensity.normal;
      return LumaResponsive(
        select: (width) => (
          columns: battleColumns(width),
          narrow: width < 460,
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
                  SizedBox(
                    height: normal
                        ? gap
                        : short
                        ? 4
                        : 8,
                  ),
                  const Divider(),
                  Padding(
                    padding: EdgeInsets.symmetric(
                      vertical: normal
                          ? gap + 5
                          : short
                          ? 5
                          : 10,
                    ),
                    child: _Overview(
                      _log.selection,
                      filtered: _filter != noFilters,
                      account: account,
                      inline: layout.inline,
                      roomy: layout.roomy,
                    ),
                  ),
                  if (short)
                    Row(
                      children: [
                        filters(),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 1,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: SyncLine(widget.data),
                          ),
                        ),
                      ],
                    )
                  else ...[
                    Row(
                      children: [
                        Text(
                          context.l10n.recentMatches,
                          style: context.type.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: layout.narrow && _filter != noFilters
                                ? IconButton(
                                    tooltip: context.l10n.resetFilters,
                                    icon: const Icon(Icons.restart_alt_rounded),
                                    onPressed: () => _setFilter(noFilters),
                                  )
                                : SyncLine(widget.data),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: normal ? 10 : 6),
                    filters(showReset: !layout.narrow),
                  ],
                  SizedBox(height: short ? 6 : 12),
                ],
              ),
            ),
            if (_page.games.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 30),
                  child: Column(
                    children: [
                      LumaStatus.empty(title: context.l10n.noFilteredMatches),
                      TextButton(
                        onPressed: () => _setFilter(noFilters),
                        child: Text(context.l10n.resetFilters),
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
                density: density,
                refresh: refresh,
              ),
            SliverToBoxAdapter(child: SizedBox(height: normal ? 10 : 4)),
          ],
        ),
      );
    }

    // 只在可用高度跨档时改变间距，不在拖动窗口时逐帧重建表格。
    BattleDensity? previous;
    Widget? content;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final historyList = LayoutBuilder(
      builder: (_, box) {
        final density =
            _size != 10 || box.maxWidth < 748 * scale || box.maxHeight >= 756
            ? BattleDensity.normal
            : box.maxHeight >= 670
            ? BattleDensity.compact
            : box.maxHeight >= 610
            ? BattleDensity.short
            : BattleDensity.tight;
        if (previous != density) {
          content = list(density);
          previous = density;
        }
        return content!;
      },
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
