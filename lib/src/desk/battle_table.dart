import 'dart:async';

import 'package:luma/foundation.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/desk/game_labels.dart';
import 'package:luma/src/desk/report_page.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

enum BattleDensity { normal, compact, short, tight }

typedef BattleColumns = ({
  bool wide,
  bool details,
  bool objective,
  bool shooting,
  bool heroName,
});

BattleColumns battleColumns(double width) => (
  wide: width >= 545,
  details: width >= 620,
  objective: width >= 687,
  shooting: width >= 804,
  heroName: width >= 1010,
);

/// 基本战绩先绘制，再补本页附加列。切换筛选时复用同一玩家已经加载的局次。
class BattleTable extends StatefulWidget {
  const BattleTable({
    required this.account,
    required this.page,
    required this.api,
    required this.columns,
    required this.refresh,
    this.density = BattleDensity.normal,
    super.key,
  });
  final int account;
  final BattlePage page;
  final DeadlockApi api;
  final BattleColumns columns;
  final BattleDensity density;
  final int refresh;

  @override
  State<BattleTable> createState() => _BattleTableState();
}

class _BattleTableState extends State<BattleTable> {
  final _stats = <int, CombatStats>{};
  final _waiting = <int>{};
  Timer? _delay;
  int _generation = 0;
  ResourceFailure? _failure;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(BattleTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.account != widget.account ||
        oldWidget.api != widget.api ||
        oldWidget.refresh != widget.refresh) {
      _generation++;
      _stats.clear();
      _waiting.clear();
      _schedule();
    } else if (oldWidget.page != widget.page ||
        oldWidget.columns.details != widget.columns.details) {
      _schedule();
    }
  }

  void _schedule() {
    _delay?.cancel();
    _failure = null;
    if (!widget.columns.details) return;
    // 连续翻页或调整筛选时，等停在目标页再查。
    _delay = Timer(const Duration(milliseconds: 90), () => unawaited(_load()));
  }

  Future<void> _load() async {
    final generation = _generation;
    final ids = widget.page.games
        .map((e) => e.id)
        .where((id) => !_stats.containsKey(id) && !_waiting.contains(id))
        .toSet();
    if (ids.isEmpty) return;
    _waiting.addAll(ids);
    bool active() => mounted && generation == _generation;
    bool visible() => widget.page.games.any((g) => ids.contains(g.id));
    try {
      await for (final data in widget.api.combat(widget.account, ids).open()) {
        if (!active()) return;
        for (final entry in data.value.entries) {
          if (ids.contains(entry.key)) _stats[entry.key] = entry.value;
        }
        while (_stats.length > 512) {
          _stats.remove(_stats.keys.first);
        }
        if (visible()) setState(() => _failure = data.failure);
      }
    } on Exception catch (e) {
      if (active() && visible()) {
        setState(
          () => _failure = e is ResourceFailure
              ? e
              : const ResourceFailure(FailureKind.invalid),
        );
      }
    } finally {
      if (active()) _waiting.removeAll(ids);
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final games = widget.page.games;
    final now = DateTime.now();
    final wide = widget.columns.wide;
    final compact = context.luma.gap < 16;
    final short = widget.density == BattleDensity.tight;
    final rowPadding = short
        ? 1.5
        : compact || widget.density != BattleDensity.normal
        ? 3.0
        : 5.0;
    return SliverMainAxisGroup(
      slivers: [
        if (_failure != null && widget.columns.details)
          SliverToBoxAdapter(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  context.l10n.battlePartial(messageFor(context, _failure)),
                  style: context.type.bodySmall,
                ),
                TextButton(
                  onPressed: () => setState(_schedule),
                  child: Text(context.l10n.retry),
                ),
              ],
            ),
          ),
        if (wide)
          SliverToBoxAdapter(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: context.luma.inset,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                child: _Columns(columns: widget.columns, now: now),
              ),
            ),
          ),
        SliverList.builder(
          itemCount: games.length,
          itemBuilder: (context, index) {
            final game = games[index];
            final color = _color(context, game.outcome);
            final radius = BorderRadius.vertical(
              top: index == 0 && !wide
                  ? const Radius.circular(14)
                  : Radius.zero,
              bottom: index == games.length - 1
                  ? const Radius.circular(16)
                  : Radius.zero,
            );
            return Material(
              color: context.luma.panel,
              borderRadius: radius,
              child: InkWell(
                key: Key('match-${game.id}'),
                borderRadius: radius,
                onTap: () =>
                    openReport(context, game.id, account: widget.account),
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Positioned(
                      left: 0,
                      child: Container(
                        width: 3.5,
                        height: 27,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: wide ? rowPadding : 11,
                      ),
                      child: wide
                          ? _Columns(
                              smallIcon: short,
                              columns: widget.columns,
                              game: game,
                              stats: _stats[game.id],
                              now: now,
                            )
                          : _CompactRow(game, now),
                    ),
                    if (index > 0 || wide)
                      Positioned(
                        left: 12,
                        right: 12,
                        top: 0,
                        child: Divider(color: context.luma.line),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

Color _color(BuildContext context, Outcome outcome) => switch (outcome) {
  Outcome.win => winColor(context),
  Outcome.loss => lossColor(context),
  _ => context.colors.onSurfaceVariant,
};

String _short(int? number) => number == null
    ? '—'
    : number < 1000
    ? number.toString()
    : '${(number / 1000).toStringAsFixed(1)}k';

String _pct(double? number) => number == null ? '—' : '${number.round()}%';

String _timeAgo(BuildContext context, DateTime now, DateTime played) {
  final span = now.difference(played);
  if (span.isNegative || span.inDays >= 2) return dateText(played);
  if (span.inHours >= 1) return context.l10n.hoursAgo(span.inHours);
  if (span.inMinutes >= 1) return context.l10n.minutesAgo(span.inMinutes);
  return context.l10n.justNow;
}

class _ModeLabel extends StatelessWidget {
  const _ModeLabel(this.game);
  final PlayedGame game;

  @override
  Widget build(BuildContext context) {
    final delta = game.kind == MatchKind.ranked ? game.rankDelta : null;
    final change = delta == null
        ? ''
        : delta > 0
        ? ' +$delta'
        : ' $delta';
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: context.luma.inset,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text.rich(
          TextSpan(
            text: context.l10n.matchMode(game.kind),
            children: [
              if (delta != null)
                TextSpan(
                  text: change,
                  style: TextStyle(
                    color: delta > 0
                        ? winColor(context)
                        : delta < 0
                        ? lossColor(context)
                        : null,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.type.labelMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// 表头和行共用相同的列定义。宽度为计入系统字号后的逻辑宽度。
class _Columns extends StatelessWidget {
  const _Columns({
    this.smallIcon = false,
    required this.columns,
    required this.now,
    this.game,
    this.stats,
  });
  final BattleColumns columns;
  final DateTime now;
  final bool smallIcon;
  final PlayedGame? game;
  final CombatStats? stats;

  @override
  Widget build(BuildContext context) {
    final g = game;
    final withName = columns.heroName;
    final header = context.type.labelMedium?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    final normal = context.type.bodyMedium?.copyWith(
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    Widget cell(
      String label,
      String value,
      int flex, {
      bool end = false,
      String? hint,
    }) {
      final text = Text(
        g == null ? label : value,
        style: g == null ? header : normal,
        textAlign: end ? TextAlign.end : TextAlign.start,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
      // 额外宽度留给列间距。侧栏推移时短数字保持稳定宽度，无需逐帧排版。
      return Expanded(
        flex: flex,
        child: Align(
          alignment: end ? Alignment.centerRight : Alignment.centerLeft,
          child: SizedBox(
            width: flex * scale,
            child: hint == null ? text : Tooltip(message: hint, child: text),
          ),
        ),
      );
    }

    final hero = g == null ? null : AtlasScope.read(context).heroName(g.hero);
    final color = g == null ? null : _color(context, g.outcome);
    final result = switch (g?.outcome) {
      Outcome.win => context.l10n.shortWin,
      Outcome.loss => context.l10n.shortLoss,
      Outcome.unscored => '—',
      _ => '?',
    };
    return Row(
      children: [
        Expanded(
          flex: withName ? 148 : 76,
          child: g == null
              ? Text(context.l10n.hero, style: header)
              : Row(
                  children: [
                    Tooltip(
                      message: context.l10n.outcome(g.outcome),
                      child: Text(
                        result,
                        style: normal?.copyWith(
                          color: color,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 9),
                    HeroIcon(g.hero, size: smallIcon ? 27 : 32),
                    if (withName) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          hero!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: normal,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
        ),
        cell(
          'K / D / A',
          g?.performance.kda ?? '',
          112,
          hint: g == null ? context.l10n.kdaLabel : null,
        ),
        if (columns.details)
          cell(
            context.l10n.damage,
            _short(stats?.damage),
            73,
            hint: g == null
                ? context.l10n.damageHelp
                : stats?.damage == null
                ? null
                : amount(stats!.damage),
          ),
        if (columns.objective)
          cell(
            context.l10n.objectDamage,
            _short(stats?.objective),
            84,
            hint: g == null
                ? context.l10n.objectDamageHelp
                : stats?.objective == null
                ? null
                : amount(stats!.objective),
          ),
        cell(
          context.l10n.netWorth,
          _short(g?.performance.souls),
          78,
          hint: g == null ? null : amount(g.performance.souls),
        ),
        if (columns.shooting) ...[
          cell(
            context.l10n.accuracy,
            _pct(stats?.accuracy),
            61,
            hint: g == null ? context.l10n.accuracyHelp : null,
          ),
          cell(
            context.l10n.headshot,
            _pct(stats?.headshots),
            61,
            hint: g == null ? context.l10n.headshotHelp : null,
          ),
        ],
        cell(context.l10n.duration, durationText(g?.seconds), 74),
        Expanded(
          flex: 104,
          child: g == null
              ? Text(context.l10n.mode, style: header)
              : _ModeLabel(g),
        ),
        cell(
          context.l10n.time,
          g == null ? '' : _timeAgo(context, now, g.time),
          110,
          end: true,
          hint: g == null
              ? null
              : '${dateText(g.time, withYear: true)} · #${g.id}',
        ),
      ],
    );
  }
}

class _CompactRow extends StatelessWidget {
  const _CompactRow(this.game, this.now);
  final PlayedGame game;
  final DateTime now;
  @override
  Widget build(BuildContext context) {
    final hero = AtlasScope.of(context).heroName(game.hero);
    return Row(
      children: [
        HeroIcon(game.hero, size: 38),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$hero  ·  ${context.l10n.outcome(game.outcome)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.type.titleSmall?.copyWith(
                  color: _color(context, game.outcome),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${game.performance.kda}  ·  ${durationText(game.seconds)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.type.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _ModeLabel(game),
            const SizedBox(height: 3),
            Text(
              _timeAgo(context, now, game.time),
              style: context.type.bodySmall,
            ),
          ],
        ),
      ],
    );
  }
}
