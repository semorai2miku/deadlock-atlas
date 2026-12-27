import 'package:flutter/services.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/reports.dart';
import 'package:luma/src/deadlock/query.dart';
import 'package:luma/src/desk/field/replay.dart';
import 'package:luma/src/desk/field/source.dart';
import 'package:luma/src/desk/game_labels.dart';
import 'package:luma/src/desk/report_board.dart';
import 'package:luma/src/desk/report_equipment.dart';
import 'package:luma/src/desk/report_timeline.dart';
import 'package:luma/src/desk/report_trends.dart';
import 'package:luma/src/desk/report_widgets.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

void openReport(BuildContext context, int id, {int? account}) =>
    pushPage(context, MatchDetails(id, account: account));

/// 战绩行、首页、比赛号查询都从这里进入。来源账号只控制初始选中项。
class MatchDetails extends StatelessWidget {
  const MatchDetails(this.id, {this.account, super.key});
  final int id;
  final int? account;

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    return PageRouteFrame(
      title: context.l10n.matchId(id),
      action: IconButton(
        tooltip: context.l10n.copyMatchId,
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: '$id'));
          if (context.mounted) notifyUser(context, context.l10n.matchIdCopied);
        },
        icon: const Icon(Icons.copy_rounded),
      ),
      body: QueryView<List<MatchReport>>(
        query: desk.api.match(id),
        builder: (context, snapshot, reload) {
          final match = snapshot.value.firstOrNull;
          if (match == null) {
            return Center(
              child: SingleChildScrollView(
                child: LumaStatus.failure(
                  title: context.l10n.noReport,
                  retry: reload,
                ),
              ),
            );
          }
          final accounts = match.accounts;
          Widget details(Map<int, PublicProfile> profiles) => _ReportBody(
            key: ValueKey(match.id),
            data: ReportData(
              match,
              profiles,
              account ?? desk.library.linkedAccount,
            ),
            snapshot: snapshot,
            refresh: reload,
          );
          if (accounts.isEmpty || accounts.length > 24) {
            return details(const {});
          }
          return QueryView<Map<int, PublicProfile>>(
            query: desk.api.participants(accounts),
            builder: (context, names, _) => details(names.value),
            fallback: (context, _, _) => details(const {}),
          );
        },
      ),
    );
  }
}

enum _View {
  board,
  equipment,
  trend,
  timeline,
  replay;

  String title(BuildContext context) => switch (this) {
    board => context.l10n.scoreboard,
    equipment => context.l10n.itemsAndSkills,
    trend => context.l10n.economyAndDamage,
    timeline => context.l10n.timeline,
    replay => context.l10n.fieldReplay,
  };
}

class _ReportBody extends StatefulWidget {
  const _ReportBody({
    required this.data,
    required this.snapshot,
    required this.refresh,
    super.key,
  });
  final ReportData data;
  final Snapshot<List<MatchReport>> snapshot;
  final VoidCallback refresh;
  @override
  State<_ReportBody> createState() => _ReportBodyState();
}

class _ReportBodyState extends State<_ReportBody> {
  _View _view = _View.board;
  Participant? _selected;
  // 所有人共享同一个比赛时刻。切换参赛者或暂时打开战绩时保留进度。
  final _playhead = ValueNotifier<int?>(null);

  @override
  void dispose() {
    _playhead.dispose();
    super.dispose();
  }

  void _inspect(Participant player) => setState(() {
    _selected = player;
    _view = _View.equipment;
  });

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final match = data.match;
    final player = match.players.contains(_selected)
        ? _selected
        : data.player(_selected?.slot, _selected?.account);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ScoreHeader(match, widget.snapshot, widget.refresh),
        const SizedBox(height: 6),
        Padding(
          padding: EdgeInsets.only(bottom: context.luma.gap),
          child: Wrap(
            runSpacing: 4,
            spacing: 5,
            children: [
              for (final page in _View.values)
                if (page != _View.replay || match.kind != MatchKind.brawl)
                  ChoiceChip(
                    label: Text(page.title(context)),
                    showCheckmark: false,
                    selected: _view == page,
                    onSelected: (_) => setState(() => _view = page),
                  ),
            ],
          ),
        ),
        Expanded(
          child: switch (_view) {
            _View.board => MatchBoard(data, _inspect),
            _View.equipment =>
              player == null
                  ? ReportEmpty(context.l10n.noProfile)
                  : ReportEquipment(data, player, _inspect, _playhead),
            _View.trend => ReportTrends(match),
            _View.timeline => ReportTimeline(data, player),
            _View.replay => FieldSource(
              builder: (map) =>
                  ReplayReader(map, match.id, playhead: _playhead),
            ),
          },
        ),
      ],
    );
  }
}

class _ScoreHeader extends StatelessWidget {
  const _ScoreHeader(this.match, this.snapshot, this.refresh);
  final MatchReport match;
  final Snapshot<List<MatchReport>> snapshot;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) {
    final rounds = match.rounds;
    Widget score(int side, int? value) => Text(
      value?.toString() ?? '—',
      style: context.type.headlineSmall?.copyWith(
        fontWeight: FontWeight.w800,
        color: teamColor(context, side),
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return LumaResponsive(
      select: (width) => width >= 670
          ? 2
          : width >= 440
          ? 1
          : 0,
      builder: (size) => Row(
        children: [
          score(0, rounds?.first ?? match.kills(0)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            child: Text('∶', style: context.type.titleMedium),
          ),
          score(1, rounds?.second ?? match.kills(1)),
          const SizedBox(width: 10),
          if (size > 0) ...[
            Text(
              rounds == null ? context.l10n.kills : context.l10n.round,
              style: context.type.bodySmall,
            ),
            const SizedBox(width: 24),
          ],
          Expanded(
            child: Tooltip(
              message:
                  '${dateText(match.time, withYear: true)}  ·  ${context.l10n.matchMode(match.kind)}  ·  ${durationText(match.seconds)}',
              child: Text(
                [
                  if (size == 0 && rounds != null) context.l10n.round,
                  context.l10n.matchMode(match.kind),
                  durationText(match.seconds),
                  if (size > 0) dateText(match.time),
                ].join('   ·   '),
                style: context.type.titleSmall,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
          ),
          if (size == 2)
            Flexible(child: SyncLine(snapshot))
          else if (snapshot.failure != null)
            Tooltip(
              message: messageFor(context, snapshot.failure),
              child: const Icon(Icons.cloud_off_outlined, size: 18),
            ),
          IconButton(
            tooltip: context.l10n.refreshMatch,
            onPressed: snapshot.refreshing ? null : refresh,
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
        ],
      ),
    );
  }
}
