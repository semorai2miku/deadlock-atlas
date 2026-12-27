import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/reports.dart';
import 'package:luma/src/desk/report_widgets.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

enum _Events { all, objectives, defeats, personal }

class ReportTimeline extends StatefulWidget {
  const ReportTimeline(this.data, this.player, {super.key});
  final ReportData data;
  final Participant? player;
  @override
  State<ReportTimeline> createState() => _ReportTimelineState();
}

class _ReportTimelineState extends State<ReportTimeline> {
  _Events _filter = _Events.all;

  @override
  Widget build(BuildContext context) {
    final match = widget.data.match;
    final focus = widget.player;
    final moments = <({int time, Widget child})>[
      if (_filter == _Events.all || _filter == _Events.objectives) ...[
        for (final e in match.objectives)
          (time: e.time, child: _ObjectiveLine(e)),
        for (final e in match.midBosses) (time: e.time, child: _BossLine(e)),
      ],
      if (_filter != _Events.objectives)
        for (final victim in match.players)
          for (final event in victim.defeats)
            if (_filter != _Events.personal ||
                victim == focus ||
                (focus?.slot != null && event.killerSlot == focus?.slot))
              (
                time: event.time,
                child: _DefeatLine(widget.data, victim, event),
              ),
    ]..sort((a, b) => a.time.compareTo(b.time));
    return ListView.builder(
      key: ValueKey(_filter),
      itemCount: moments.isEmpty ? 2 : moments.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final group in _Events.values)
                  if (group != _Events.personal || focus != null)
                    ChoiceChip(
                      label: Text(switch (group) {
                        _Events.all => context.l10n.allEvents,
                        _Events.objectives => context.l10n.objectives,
                        _Events.defeats => context.l10n.killsAndDeaths,
                        _Events.personal => context.l10n.onlyShow(
                          AtlasScope.of(context).heroName(focus!.hero),
                        ),
                      }),
                      selected: _filter == group,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _filter = group),
                    ),
              ],
            ),
          );
        }
        if (moments.isEmpty) return Text(context.l10n.noEvents);
        final event = moments[i - 1];
        return DecoratedBox(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: context.luma.line)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 62,
                  child: Text(
                    durationText(event.time),
                    style: context.type.labelLarge?.copyWith(
                      color: context.colors.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Expanded(child: event.child),
              ],
            ),
          ),
        );
      },
    );
  }
}

String _objective(BuildContext context, String code) {
  final names = {
    'Tier1Lane': context.l10n.guardian,
    'Tier2Lane': context.l10n.walker,
    'BarrackBossLane': context.l10n.baseGuardian,
    'TitanShieldGenerator': context.l10n.shrine,
  };
  for (final prefix in names.keys) {
    if (code.startsWith(prefix)) {
      final suffix = code.substring(prefix.length);
      return '${names[prefix]} $suffix'.trim();
    }
  }
  return switch (code) {
    'Titan' => context.l10n.patron,
    'Core' => context.l10n.core,
    '' => context.l10n.structure,
    _ => code,
  };
}

class _ObjectiveLine extends StatelessWidget {
  const _ObjectiveLine(this.event);
  final Objective event;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 10,
    runSpacing: 5,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Icon(
        Icons.shield_outlined,
        size: 24,
        color: context.colors.onSurfaceVariant,
      ),
      if (event.owner case final int side) TeamLabel(side),
      Text(context.l10n.destroyed(_objective(context, event.name))),
    ],
  );
}

class _BossLine extends StatelessWidget {
  const _BossLine(this.event);
  final MidBoss event;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 10,
    runSpacing: 5,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Icon(Icons.diamond_outlined, color: context.colors.primary),
      if (event.killer case final int side) TeamLabel(side),
      Text(
        event.killer == null
            ? context.l10n.midBossFell
            : context.l10n.killedMidBoss,
      ),
      if (event.claimed case final int team)
        Text(
          context.l10n.bonus(sideName(context, team)),
          style: context.type.bodyMedium?.copyWith(
            color: teamColor(context, team),
          ),
        ),
    ],
  );
}

class _DefeatLine extends StatelessWidget {
  const _DefeatLine(this.data, this.victim, this.event);
  final ReportData data;
  final Participant victim;
  final Defeat event;
  @override
  Widget build(BuildContext context) {
    final killer = data.match.bySlot(event.killerSlot);
    final recorded = killer != null && killer != victim;
    Widget role(Participant p) => Tooltip(
      message: data.name(context, p),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          HeroIcon(p.hero, size: 28),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              AtlasScope.of(context).heroName(p.hero),
              style: context.type.titleSmall?.copyWith(
                color: teamColor(context, p.team),
              ),
            ),
          ),
        ],
      ),
    );
    return Wrap(
      spacing: 10,
      runSpacing: 5,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (recorded) ...[role(killer), Text(context.l10n.killed)],
        role(victim),
        if (!recorded) Text(context.l10n.died),
        if (event.duration case final int seconds)
          Text(
            context.l10n.deadFor(seconds),
            style: context.type.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}
