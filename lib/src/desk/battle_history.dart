import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/deadlock/query.dart';
import 'package:luma/src/desk/battle_filters.dart';
import 'package:luma/src/desk/battle_table.dart';
import 'package:luma/src/desk/player_header.dart';
import 'package:luma/src/desk/player_widgets.dart';
import 'package:luma/src/desk/profile.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

class BattleHistory extends StatelessWidget {
  const BattleHistory(this.account, {super.key});
  final int account;

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final mine = desk.library.linkedAccount == account;
    return QueryView<MatchHistory>(
      query: desk.api.history(account),
      refreshKey: desk.versionOf(account),
      onData: (history) {
        if (history.games.isNotEmpty) desk.remember(account);
      },
      fallback: (context, error, retry) => Column(
        children: [
          PageHead(mine ? '我的战绩' : '玩家战绩', back: desk.openSearch),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: error == null
                    ? const LumaStatus.loading(title: '正在读取战绩')
                    : LumaStatus.failure(
                        title: messageFor(error),
                        retry: retry,
                      ),
              ),
            ),
          ),
        ],
      ),
      builder: (context, data, _) =>
          _HistoryView(data: data, account: account, mine: mine),
    );
  }
}

class _HistoryView extends StatefulWidget {
  const _HistoryView({
    required this.data,
    required this.account,
    required this.mine,
  });
  final Snapshot<MatchHistory> data;
  final int account;
  final bool mine;
  @override
  State<_HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends State<_HistoryView> {
  final _scroll = ScrollController();
  BattleSelection _filter = noFilters;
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
    _log = BattleLog(
      widget.data.value,
      hero: _filter.hero,
      mode: _filter.mode,
      outcome: _filter.result,
    );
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
    return LumaResponsive(
      select: (width) => (
        columns: battleColumns(width),
        inline: width >= 748,
        roomy: width >= 880,
      ),
      builder: (layout) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: CustomScrollView(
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
                          title: widget.mine ? '我的战绩' : '玩家战绩',
                          leading: IconButton(
                            tooltip: '返回查询',
                            onPressed: desk.openSearch,
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                          action: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: '重新查询  Ctrl K',
                                onPressed: desk.openSearch,
                                icon: const Icon(Icons.search_rounded),
                              ),
                              if (widget.mine)
                                IconButton(
                                  tooltip: '查看我的角色',
                                  onPressed: () => desk.select(Section.profile),
                                  icon: const Icon(Icons.person_pin_outlined),
                                )
                              else
                                IconButton(
                                  tooltip: '关联为我的角色',
                                  onPressed: () =>
                                      linkAccount(context, candidate: account),
                                  icon: const Icon(Icons.link_rounded),
                                ),
                              IconButton(
                                tooltip: '刷新战绩',
                                onPressed: widget.data.refreshing
                                    ? null
                                    : () => desk.refreshPlayer(account),
                                icon: const Icon(Icons.refresh_rounded),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: gap),
                        const Divider(),
                        if (!empty) ...[
                          Padding(
                            padding: EdgeInsets.symmetric(vertical: gap + 5),
                            child: _Overview(
                              history,
                              account: account,
                              inline: layout.inline,
                              roomy: layout.roomy,
                            ),
                          ),
                          Row(
                            children: [
                              Text(
                                '最近对局',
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
                          if (_filter != noFilters && _page.total != 0) ...[
                            const SizedBox(height: 10),
                            Text(
                              '筛选结果  ${_page.total} 场  ·  ${_log.results.wins} 胜 ${_log.results.losses} 负  ·  胜率 ${_log.results.percentage}',
                              style: context.type.bodySmall,
                            ),
                          ],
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
                              title: empty ? '暂无公开战绩' : '没有符合条件的对局',
                              message: empty
                                  ? '请核对账号，刚结束的比赛可能还未收录。'
                                  : '可更换英雄、模式或对局结果。',
                            ),
                            TextButton(
                              onPressed: empty
                                  ? () => desk.refreshPlayer(account)
                                  : () => _setFilter(noFilters),
                              child: Text(empty ? '重新查询' : '清空筛选'),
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
            ),
            if (_page.total > 0)
              BattlePager(
                page: _page,
                onPage: _turn,
                onSize: (n) => _turn(1, size: n),
              ),
          ],
        );
      },
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview(
    this.history, {
    required this.account,
    required this.inline,
    required this.roomy,
  });
  final MatchHistory history;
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
          '整体胜率',
          overall.percentage,
          '全部模式 · ${overall.wins} 胜 ${overall.losses} 负\n胜负明确的 ${overall.scored} 场计入胜率',
        ),
        SizedBox(width: roomy ? 44 : 30),
        metric(
          '综合 KDA',
          history.overallKda?.toStringAsFixed(2) ?? '—',
          '按战绩完整且胜负明确的比赛计算\n总击杀与助攻之和 ÷ 总死亡，零死亡按 1 计',
        ),
        SizedBox(width: roomy ? 44 : 30),
        metric(
          '收录场次',
          amount(overall.total),
          '全部已收录的公开对局，按比赛号去重\n包括 ${overall.total - overall.scored} 场未计入胜率的对局',
        ),
      ],
    );
    final strip = FormStrip(history, account: account, stripOnly: true);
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
