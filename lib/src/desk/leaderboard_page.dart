import 'dart:async';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/leaderboard.dart';
import 'package:luma/src/deadlock/query.dart';
import 'package:luma/src/desk/leaderboard_rows.dart';
import 'package:luma/src/desk/leaderboard_table.dart';
import 'package:luma/src/desk/page_jump.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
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
  static const _days = [7, 14, 30];
  List<LadderPeriod> _recent = _days.map(LadderFilter.recent).toList();
  late LadderPeriod _period = _recent.first;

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
    _lastHero = _hero.value ?? _lastHero;
    _top();
  }

  void _top() {
    if (_scroll.hasClients && _scroll.offset > 0) _scroll.jumpTo(0);
  }

  void _refresh() => setState(() {
    final index = _recent.indexOf(_period);
    _recent = _days.map(LadderFilter.recent).toList();
    if (index >= 0) _period = _recent[index];
    _revision++;
  });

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
      notifyUser(context, '正在获取英雄列表，请稍后再试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    return ValueListenableBuilder<int?>(
      valueListenable: _hero,
      builder: (_, hero, _) {
        final filter = LadderFilter(_period, hero: hero, page: _pageNumber);
        // 赛季列表是附加选项，加载或不可用时近期榜照常查询。
        Widget board(List<LadderPeriod> seasons) => QueryView<LadderPage>(
          query: desk.api.leaderboard(filter),
          refreshKey: _revision,
          fallback: (_, error, retry) =>
              _page(desk, filter, seasons, retry, error: error),
          builder: (_, snapshot, retry) =>
              _page(desk, filter, seasons, retry, snapshot: snapshot),
        );
        return QueryView<List<LadderPeriod>>(
          query: desk.api.rankedSeasons(),
          refreshKey: _revision,
          fallback: (_, _, _) => board(const []),
          builder: (_, data, _) => board(data.value),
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
            ? _status(empty: rows != null, error: error, retry: retry)
            : LadderRows(
                rows,
                filter,
                columns,
                needle: _search.text.trim().toLowerCase(),
                region: _region,
                revision: _revision,
              );
        return Padding(
          padding: EdgeInsets.only(bottom: context.luma.gap),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _heading(busy: busy, compact: columns.compact),
              if (fixed) controls,
              Expanded(
                child: _table(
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
    '玩家排行',
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!compact) ...[
          SizedBox(width: 238, child: _searchBox()),
          const SizedBox(width: 10),
        ],
        IconButton(
          tooltip: '排行说明',
          onPressed: () => _explain(context),
          icon: const Icon(Icons.info_outline_rounded),
        ),
        IconButton(
          tooltip: '刷新排行',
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
      hintText: '本页昵称或 ID',
      prefixIcon: const Icon(Icons.search_rounded, size: 20),
      suffixIcon: _search.text.isEmpty
          ? null
          : IconButton(
              tooltip: '清空筛选',
              onPressed: () {
                _top();
                setState(_search.clear);
              },
              icon: const Icon(Icons.close_rounded, size: 18),
            ),
    ),
  );

  Widget _table({
    required Widget? toolbar,
    required Widget? heading,
    required Widget content,
  }) {
    final list = CustomScrollView(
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
      ],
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
    required Object? error,
    required VoidCallback retry,
  }) {
    final Widget status;
    if (error != null) {
      status = LumaStatus.failure(
        title: messageFor(error),
        message: _period == _recent.first ? null : '可切换到近 7 天查看近期排行',
        retry: retry,
      );
    } else if (empty) {
      status = _pageNumber == 1
          ? const LumaStatus.empty(title: '这个时间段暂无符合条件的玩家')
          : LumaStatus.empty(title: '本页没有排名', message: '请切换到较小的页码，或返回第一页');
    } else {
      status = const LumaStatus.loading(title: '正在读取玩家排行');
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
    final local = _region != null || _search.text.trim().isNotEmpty;
    final periods = {..._recent, ...seasons, _period}.toList();
    final last = data?.value.entries.lastOrNull?.position;
    final range = last == null ? '全球排行' : '全球 ${filter.start}–$last 名';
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
                    label: Text(mode ? '英雄排行' : '全局段位'),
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
              value: _period,
              options: periods,
              width: 132,
              menuWidth: 190,
              label: (period) => period.label,
              optionKey: (period) => ValueKey('ladder-period-${period.start}'),
              onChanged: (period) {
                _top();
                setState(() {
                  _period = period;
                  _pageNumber = 1;
                });
              },
            ),
            LumaSelect<LadderRegion?>(
              key: const Key('ladder-region'),
              value: _region,
              options: const [null, ...LadderRegion.values],
              label: (r) => r?.label ?? '全部地区',
              accent: _region != null,
              optionKey: (r) => ValueKey('ladder-region-${r?.name}'),
              onChanged: (r) {
                _top();
                setState(() => _region = r);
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
            Text(
              '$range  ·  ${byHero ? '该英雄' : ''}天梯至少 ${LadderFilter.minimum} 场  ·  ${local ? '本页筛选，保留全球名次' : '按段位积分排序'}',
              style: context.type.bodySmall,
            ),
            if (data != null) SyncLine(data),
            _pager(data?.value.hasNext ?? false),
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
        tooltip: '返回第一页',
        onPressed: _pageNumber > 1 ? () => _changePage(1) : null,
        icon: const Icon(Icons.first_page_rounded),
      ),
      PageButton(
        tooltip: '上一页',
        onPressed: _pageNumber > 1 ? () => _changePage(_pageNumber - 1) : null,
        icon: const Icon(Icons.chevron_left_rounded),
      ),
      PageJump(number: _pageNumber, onPage: _changePage, id: 'ladder-page'),
      PageButton(
        tooltip: '下一页',
        onPressed: hasNext ? () => _changePage(_pageNumber + 1) : null,
        icon: const Icon(Icons.chevron_right_rounded),
      ),
    ],
  );
}

Future<void> _explain(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('排行说明'),
    scrollable: true,
    content: const SizedBox(
      width: 430,
      child: Text(
        '数据来自 Deadlock API 收录的普通天梯对局。近期按 UTC 自然日统计，赛季按游戏公布的时间段统计。\n\n'
        '全局榜统计所有英雄，英雄榜只统计所选英雄的天梯对局。两张榜都按接口提供的段位积分排列，常用英雄取同期出场最多的三位。\n\n'
        '地区取自近期主要对局服务器。每页最多 100 人，地区、昵称和账号 ID 只筛选当前页。胜负统计与榜单场次不一致时显示「—」。\n\n'
        '点击玩家查看公开战绩。英雄榜会自动选中对应英雄，进入对局后可按时间查看装备与技能。',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('知道了'),
      ),
    ],
  ),
);
