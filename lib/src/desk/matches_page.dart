import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/desk/player_widgets.dart';
import 'package:luma/src/desk/profile.dart';
import 'package:luma/src/desk/report_page.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

class MatchesPage extends StatelessWidget {
  const MatchesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AtlasScope.of(context);
    final account = state.current;
    return account == null
        ? const _SearchPage()
        : _Timeline(account, key: ValueKey(account));
  }
}

class _SearchPage extends StatefulWidget {
  const _SearchPage();
  @override
  State<_SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<_SearchPage> {
  final _text = TextEditingController();
  bool _match = false;
  String? _error;
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final state = AtlasScope.of(context);
    final id = _match ? parseMatchId(_text.text) : PlayerId.parse(_text.text);
    if (id == null) {
      setState(
        () => _error = _match ? '请填写数字比赛号' : '请填写数字好友代码、Steam ID 或数字主页链接',
      );
      return;
    }
    setState(() => _error = null);
    if (_match) {
      openReport(context, id);
    } else {
      state.viewPlayer(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AtlasScope.of(context);
    final mine = state.library.linkedAccount;
    final recent = state.library.recent;
    final gap = context.luma.gap;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 740;
    return ReadingPage(
      children: [
        PageHead(
          '战绩查询',
          trailing: mine == null
              ? TextButton.icon(
                  onPressed: () => state.select(Section.profile),
                  icon: const Icon(Icons.person_add_alt_rounded, size: 19),
                  label: const Text('关联 Steam'),
                )
              : TextButton.icon(
                  onPressed: () => state.viewPlayer(mine),
                  icon: const Icon(Icons.person_outline_rounded),
                  label: const Text('我的战绩'),
                ),
        ),
        ClipRSuperellipse(
          borderRadius: BorderRadius.circular(context.luma.radius + 3),
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  'assets/brand/skyline.jpg',
                  fit: BoxFit.cover,
                  alignment: Alignment.topRight,
                  excludeFromSemantics: true,
                  color: compact ? const Color(0x66031328) : null,
                  colorBlendMode: BlendMode.darken,
                ),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(0x9E061C36),
                        Color(0x3D061C36),
                        Colors.transparent,
                      ],
                      stops: [.0, .58, 1.0],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(compact ? 22 : 36),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _match ? '查找一场对局' : '查找玩家战绩',
                      style: context.type.headlineMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _match ? '查看双方阵容、经济和伤害数据' : '查看最近 20 场的胜率、个人段位与常用英雄',
                      style: context.type.bodyLarge?.copyWith(
                        color: const Color(0xFFBCD4ED),
                      ),
                    ),
                    const SizedBox(height: 26),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 540),
                      child: Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(15),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: const Key('lookup'),
                                  controller: _text,
                                  focusNode: state.queryFocus,
                                  onSubmitted: (_) => _submit(),
                                  style: const TextStyle(
                                    color: Color(0xFF142C48),
                                    fontSize: 15,
                                  ),
                                  cursorColor: const Color(0xFF1455B5),
                                  onChanged: (_) {
                                    if (_error != null) {
                                      setState(() => _error = null);
                                    }
                                  },
                                  decoration: InputDecoration(
                                    filled: false,
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 14,
                                    ),
                                    prefixIcon: const Icon(
                                      Icons.search_rounded,
                                      color: Color(0xFF5B6D83),
                                      size: 22,
                                    ),
                                    border: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    hintText: _match
                                        ? '输入比赛号'
                                        : compact
                                        ? '好友代码或 Steam ID'
                                        : '输入好友代码、Steam ID 或数字主页链接',
                                    hintStyle: const TextStyle(
                                      color: Color(0xFF60728A),
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                              ),
                              FilledButton(
                                onPressed: _submit,
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(70, 46),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  backgroundColor: const Color(0xFF1764CF),
                                  foregroundColor: Colors.white,
                                ),
                                child: const Text('查询'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Color(0xFFFFCDCD)),
                        ),
                      ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 14,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TextButton.icon(
                          onPressed: () {
                            setState(() {
                              _match = !_match;
                              _text.clear();
                              _error = null;
                            });
                            state.queryFocus.requestFocus();
                          },
                          icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                          ),
                          label: Text(_match ? '切换到玩家查询' : '按比赛号查询'),
                        ),
                        if (!_match)
                          TextButton.icon(
                            onPressed: () => steamHelp(context),
                            icon: const Icon(
                              Icons.help_outline_rounded,
                              size: 16,
                            ),
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFFC7DDF8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                            ),
                            label: const Text('在哪里找 ID？'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (recent.isNotEmpty) ...[
          SizedBox(height: gap),
          Wrap(
            spacing: 9,
            runSpacing: 5,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('最近查询', style: context.type.titleSmall),
              for (final id in recent)
                InputChip(
                  label: Text('$id'),
                  onPressed: () => state.viewPlayer(id),
                  deleteButtonTooltipMessage: '移除此记录',
                  onDeleted: () async {
                    final ok = await state.change((lib) => lib.forget(id));
                    if (!ok && context.mounted) notifyUser(context, '未能移除查询记录');
                  },
                ),
            ],
          ),
        ],
        SizedBox(height: gap + 6),
        QueryView<List<MatchReport>>(
          query: state.api.latest(),
          builder: (context, data, reload) => LumaPanel(
            title: '近期公开对局',
            trailing: IconButton(
              onPressed: data.refreshing ? null : reload,
              tooltip: '更新公开对局',
              icon: const Icon(Icons.refresh_rounded, size: 21),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (data.value.isEmpty)
                  const LumaStatus.empty(title: '暂时没有已收录的公开对局')
                else
                  LumaGroup(
                    indent: 0,
                    children: [for (final m in data.value) _PublicMatch(m)],
                  ),
                const SizedBox(height: 10),
                SyncLine(data),
              ],
            ),
          ),
          fallback: (context, error, reload) => LumaPanel(
            title: '近期公开对局',
            child: error == null
                ? const LinearProgressIndicator()
                : LumaStatus.failure(title: messageFor(error), retry: reload),
          ),
        ),
      ],
    );
  }
}

class _PublicMatch extends StatelessWidget {
  const _PublicMatch(this.report);
  final MatchReport report;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final wide = bounds.maxWidth >= 720;
      final small = bounds.maxWidth < 470;
      final size = wide ? 32.0 : 24.0;
      Widget team(int side) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final member in report.team(side).take(6))
            Padding(
              padding: EdgeInsets.symmetric(horizontal: wide ? 2.5 : 1.5),
              child: HeroIcon(member.hero, size: size),
            ),
        ],
      );
      final score = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          team(0),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: wide ? 16 : 8),
            child: Text(
              '${report.kills(0) ?? '—'}  :  ${report.kills(1) ?? '—'}',
              style: context.type.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          team(1),
        ],
      );
      return InkWell(
        onTap: () => openReport(context, report.id),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
          child: Row(
            children: [
              if (!wide)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '#${report.id}  ·  ${report.mode}  ·  ${durationText(report.seconds)}',
                        style: context.type.titleSmall,
                      ),
                      if (small)
                        Text(
                          dateText(report.time),
                          style: context.type.bodySmall,
                        )
                      else ...[
                        const SizedBox(height: 8),
                        FittedBox(fit: BoxFit.scaleDown, child: score),
                      ],
                    ],
                  ),
                )
              else ...[
                SizedBox(
                  width: 126,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('#${report.id}', style: context.type.titleSmall),
                      Text(
                        dateText(report.time),
                        style: context.type.bodySmall,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: FittedBox(fit: BoxFit.scaleDown, child: score),
                ),
                SizedBox(
                  width: 102,
                  child: Text(
                    '${report.mode}  ${durationText(report.seconds)}',
                    textAlign: TextAlign.end,
                    style: context.type.bodySmall,
                  ),
                ),
              ],
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, color: context.colors.outline),
            ],
          ),
        ),
      );
    },
  );
}

class _Timeline extends StatefulWidget {
  const _Timeline(this.id, {super.key});
  final int id;
  @override
  State<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<_Timeline> {
  int _length = 20;
  @override
  Widget build(BuildContext context) {
    final state = AtlasScope.of(context);
    final account = widget.id;
    final mine = state.library.linkedAccount == account;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHead(
          mine ? '我的战绩' : '玩家战绩',
          back: () => state.openSearch(),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (MediaQuery.sizeOf(context).width > 560)
                TextButton.icon(
                  onPressed: state.openSearch,
                  icon: const Icon(Icons.search_rounded, size: 19),
                  label: const Text('重新查询  Ctrl K'),
                ),
              IconButton(
                tooltip: '刷新战绩',
                onPressed: () => state.refreshPlayer(account),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        Expanded(
          child: QueryView<MatchHistory>(
            query: state.api.history(account),
            refreshKey: state.versionOf(account),
            onData: (history) {
              if (history.games.isNotEmpty) state.remember(account);
            },
            builder: (context, data, reload) {
              final history = data.value;
              final count = history.games.length.clamp(0, _length);
              return ListView.builder(
                itemCount: count + 2,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return Padding(
                      padding: EdgeInsets.only(bottom: context.luma.gap),
                      child: LumaPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            PlayerHeader(
                              account,
                              refresh: state.versionOf(account),
                              action: mine
                                  ? IconButton(
                                      tooltip: '我的角色',
                                      onPressed: () =>
                                          state.select(Section.profile),
                                      icon: const Icon(
                                        Icons.person_pin_outlined,
                                      ),
                                    )
                                  : IconButton(
                                      tooltip: '关联为我的角色',
                                      onPressed: () => linkAccount(
                                        context,
                                        candidate: account,
                                      ),
                                      icon: const Icon(Icons.link_rounded),
                                    ),
                            ),
                            if (history.games.isNotEmpty) ...[
                              SizedBox(height: context.luma.gap),
                              const Divider(),
                              SizedBox(height: context.luma.gap),
                              FormStrip(history, account: account),
                            ],
                            const SizedBox(height: 12),
                            SyncLine(data),
                          ],
                        ),
                      ),
                    );
                  }
                  if (i == count + 1) {
                    if (count == 0) {
                      return LumaPanel(
                        child: Column(
                          children: [
                            const LumaStatus.empty(
                              title: '暂无公开战绩',
                              message: '请核对账号，刚结束的比赛可能还未收录。',
                            ),
                            TextButton(
                              onPressed: reload,
                              child: const Text('重新查询'),
                            ),
                          ],
                        ),
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      child: Center(
                        child: count < history.games.length
                            ? OutlinedButton(
                                onPressed: () => setState(() => _length += 20),
                                child: const Text('查看更多战绩'),
                              )
                            : Text(
                                '已显示全部 $count 场已收录对局',
                                style: context.type.bodySmall,
                              ),
                      ),
                    );
                  }
                  return _GameRow(
                    history.games[i - 1],
                    account,
                    first: i == 1,
                    last: i == count,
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

class _GameRow extends StatelessWidget {
  const _GameRow(
    this.game,
    this.account, {
    required this.first,
    required this.last,
  });
  final PlayedGame game;
  final int account;
  final bool first;
  final bool last;
  @override
  Widget build(BuildContext context) {
    final color = switch (game.outcome) {
      Outcome.win => winColor(context),
      Outcome.loss => lossColor(context),
      _ => context.colors.onSurfaceVariant,
    };
    final radius = Radius.circular(context.luma.radius);
    final hero = AtlasScope.of(context).heroName(game.hero);
    return Material(
      color: context.luma.panel,
      borderRadius: BorderRadius.vertical(
        top: first ? radius : Radius.zero,
        bottom: last ? radius : Radius.zero,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openReport(context, game.id, account: account),
        child: LayoutBuilder(
          builder: (context, bounds) {
            final width =
                bounds.maxWidth /
                MediaQuery.textScalerOf(context).scale(14) *
                14;
            Widget pair(String main, String sub, {Color? textColor}) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  main,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.titleSmall?.copyWith(
                    color: textColor,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.bodySmall,
                ),
              ],
            );
            return Column(
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: width < 470 ? 12 : 20,
                    vertical: context.luma.gap * .78,
                  ),
                  child: Row(
                    children: [
                      HeroIcon(game.hero, size: width < 440 ? 32 : 42),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 4,
                        child: pair(
                          hero,
                          width < 520 ? game.outcome.label : game.mode,
                          textColor: width < 520 ? color : null,
                        ),
                      ),
                      if (width >= 520)
                        Expanded(
                          flex: 3,
                          child: pair(
                            game.outcome.label,
                            durationText(game.seconds),
                            textColor: color,
                          ),
                        ),
                      Expanded(
                        flex: 4,
                        child: pair(
                          game.performance.kda,
                          width < 520
                              ? durationText(game.seconds)
                              : '击杀 / 死亡 / 助攻',
                        ),
                      ),
                      if (width >= 740)
                        Expanded(
                          flex: 3,
                          child: pair(amount(game.performance.souls), '经济'),
                        ),
                      if (width >= 385)
                        Expanded(
                          flex: 4,
                          child: pair(dateText(game.time), '#${game.id}'),
                        ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 19,
                        color: context.colors.outline,
                      ),
                    ],
                  ),
                ),
                if (!last) const Divider(indent: 20, endIndent: 20),
              ],
            );
          },
        ),
      ),
    );
  }
}
