import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/field_clock.dart';
import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/desk/field/board.dart';
import 'package:luma/src/desk/field/labels.dart';
import 'package:luma/src/desk/field/layout.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class FieldResources extends StatefulWidget {
  const FieldResources(this.map, {super.key});
  final FieldMap map;
  @override
  State<FieldResources> createState() => _FieldResourcesState();
}

class _FieldResourcesState extends State<FieldResources> {
  late final clock = FieldClock(widget.map);
  final layers = {FieldLayer.camps, FieldLayer.contests, FieldLayer.defenses};
  late FieldSite? _focus = widget.map.sites
      .where((s) => s.kind == SiteKind.boss)
      .firstOrNull;
  int _time = 480;
  int _jump = 0;
  List<FieldSite>? _sites;

  List<FieldSite> get sites => _sites ??=
      widget.map.sites.where((s) => layers.contains(s.kind.layer)).toList()
        ..sort((a, b) => b.kind.layer.index.compareTo(a.kind.layer.index));

  void _toggle(FieldLayer layer) {
    setState(() {
      _sites = null;
      if (!layers.add(layer)) {
        layers.remove(layer);
        if (_focus?.kind.layer == layer) _focus = null;
      }
    });
  }

  void _jumpTo(FieldMoment moment) {
    final kind = moment.kind;
    setState(() {
      _time = moment.second;
      _jump++;
      if (kind == null) {
        _focus = null;
        return;
      }
      if (layers.add(kind.layer)) _sites = null;
      _focus =
          moment.site ??
          sites
              .where(
                (s) =>
                    s.kind == kind &&
                    (kind != SiteKind.urn ||
                        clock.read(s, _time).phase != SitePhase.waiting),
              )
              .firstOrNull;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    Widget jumpButton({required bool forward}) {
      final event = forward ? clock.next(_time) : clock.previous(_time);
      final title = forward ? t.fieldNextMoment : t.fieldPreviousMoment;
      final kind = event?.kind;
      final tooltip = event == null
          ? title
          : [
              title,
              '${kind == SiteKind.rift ? '≈ ' : ''}${durationText(event.second)}',
              if (kind != null) t.site(kind),
            ].join(' · ');
      return IconButton(
        key: Key(forward ? 'field-next-moment' : 'field-previous-moment'),
        tooltip: tooltip,
        icon: Icon(
          forward ? Icons.skip_next_rounded : Icons.skip_previous_rounded,
          size: 22,
        ),
        onPressed: event == null ? null : () => _jumpTo(event),
      );
    }

    final generation = _jump;
    return FieldSplit(
      board: FieldBoard(
        map: widget.map,
        sites: sites,
        clock: clock,
        second: _time,
        selected: _focus,
        onSelect: (site) => setState(() => _focus = site),
      ),
      footer: FieldTimeline(
        pauseSignal: _jump,
        previous: jumpButton(forward: false),
        next: jumpButton(forward: true),
        second: _time,
        duration: FieldClock.duration,
        initialSpeed: 15,
        seek: (v) {
          // 跳转与下一帧之间可能还有一次旧播放回调。
          if (generation == _jump && _time != v) setState(() => _time = v);
        },
      ),
      panel: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FieldTitle(
            t.fieldLayers,
            trailing: Text('${sites.length}', style: context.type.labelMedium),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final layer in FieldLayer.values)
                FieldChoice(
                  t.layer(layer),
                  key: ValueKey('layer-${layer.name}'),
                  icon: layerIcon(layer),
                  active: layers.contains(layer),
                  onPressed: () => _toggle(layer),
                ),
            ],
          ),
          if (_focus case final site?) ...[
            const Divider(height: 26),
            _SiteInfo(
              site: site,
              clock: clock,
              time: _time,
              changed: () => setState(() {}),
            ),
          ],
          const Divider(height: 26),
          FieldTitle(
            t.fieldTimepoints,
            trailing: IconButton(
              key: const Key('field-reset-clock'),
              icon: const Icon(Icons.history_rounded, size: 20),
              tooltip: t.fieldResetClock,
              onPressed: () => setState(() {
                clock.reset();
                _time = 0;
                _jump++;
              }),
            ),
          ),
          for (final kind in FieldClock.highlights)
            if (widget.map.timers[kind] case final timing?)
              InkWell(
                key: ValueKey('time-${kind.name}'),
                onTap: () =>
                    _jumpTo((second: timing.first, kind: kind, site: null)),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 7,
                    horizontal: 6,
                  ),
                  child: Row(
                    children: [
                      _Dot(siteColor(kind)),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          t.site(kind),
                          style: context.type.bodyMedium,
                        ),
                      ),
                      Text(
                        '${kind == SiteKind.rift ? '≈ ' : ''}${durationText(timing.first)}',
                        style: context.type.labelLarge?.copyWith(
                          color: context.colors.primary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 16,
                        color: context.colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.color);
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    width: 11,
    height: 11,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color,
      border: Border.all(color: context.colors.outlineVariant),
    ),
  );
}

class _SiteInfo extends StatelessWidget {
  const _SiteInfo({
    required this.site,
    required this.clock,
    required this.time,
    required this.changed,
  });
  final FieldSite site;
  final FieldClock clock;
  final int time;
  final VoidCallback changed;

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final kind = site.kind;
    final rule = clock.map.timers[kind];
    final status = clock.read(site, time);
    final phase = switch (status.phase) {
      SitePhase.waiting => t.fieldWaiting,
      SitePhase.possible => t.fieldPossible,
      SitePhase.available => t.fieldActive,
      SitePhase.scheduled => t.fieldScheduled,
      SitePhase.fixed => null,
    };
    Widget row(String name, String value) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              style: context.type.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
          Text(
            value,
            style: context.type.labelLarge?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _Dot(siteColor(kind)),
            const SizedBox(width: 9),
            Expanded(
              child: SelectableText(
                t.site(kind),
                style: context.type.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (phase != null)
              Flexible(
                child: Text(
                  phase,
                  style: context.type.labelMedium?.copyWith(
                    color: context.colors.primary,
                  ),
                ),
              ),
          ],
        ),
        if (rule != null) ...[
          if (rule.first > 0)
            row(
              t.fieldFirst,
              '${kind == SiteKind.rift ? '≈ ' : ''}${durationText(rule.first)}',
            ),
          row(
            kind.respawnsOnClear ? t.fieldRespawn : t.fieldCycle,
            '${kind == SiteKind.rift ? '≈ ' : ''}${durationText(rule.interval)}',
          ),
          if (status.next case final next?)
            row(t.fieldRemaining, durationText(next - time)),
          if (kind == SiteKind.urn || kind == SiteKind.rift)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SelectableText(
                kind == SiteKind.urn ? t.fieldUrnNote : t.fieldRiftNote,
                style: context.type.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
          if (kind.respawnsOnClear)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Tooltip(
                    message: t.fieldClearHint,
                    child: FilledButton.tonalIcon(
                      key: const Key('field-clear-site'),
                      onPressed: status.phase == SitePhase.available
                          ? () {
                              clock.clear(site, time);
                              changed();
                            }
                          : null,
                      icon: const Icon(Icons.task_alt_rounded, size: 18),
                      label: Text(t.fieldClear),
                    ),
                  ),
                  if (clock.canUndo(site))
                    IconButton(
                      key: const Key('field-undo-site'),
                      tooltip: t.fieldUndo,
                      onPressed: () {
                        clock.undo(site);
                        changed();
                      },
                      icon: const Icon(Icons.undo_rounded),
                    ),
                ],
              ),
            ),
        ],
        if (site.objective case final target?)
          row(t.fieldDefenses, target.team == 0 ? t.firstTeam : t.secondTeam),
      ],
    );
  }
}
