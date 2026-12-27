import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/field_clock.dart';
import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/desk/field/board.dart';
import 'package:luma/src/desk/field/labels.dart';
import 'package:luma/src/desk/field/layout.dart';
import 'package:luma/src/desk/state.dart';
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
  static const _milestones = [
    SiteKind.weak,
    SiteKind.crate,
    SiteKind.bridge,
    SiteKind.strong,
    SiteKind.urn,
    SiteKind.rift,
  ];

  void _toggle(FieldLayer layer) {
    setState(() {
      if (!layers.add(layer)) {
        layers.remove(layer);
        if (_focus?.kind.layer == layer) _focus = null;
      }
    });
  }

  void _select(SiteKind kind) {
    final candidates = widget.map.sites.where((s) => s.kind == kind);
    if (candidates.isEmpty) return;
    setState(() {
      layers.add(kind.layer);
      _focus = candidates.first;
      _time = widget.map.timers[kind]!.first;
      _jump++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final sites =
        widget.map.sites.where((s) => layers.contains(s.kind.layer)).toList()
          ..sort((a, b) => b.kind.layer.index.compareTo(a.kind.layer.index));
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
        key: ValueKey(_jump),
        second: _time,
        duration: 5400,
        initialSpeed: 15,
        seek: (v) => setState(() => _time = v),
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
          for (final kind in _milestones)
            if (widget.map.timers[kind] case final timing?)
              InkWell(
                key: ValueKey('time-${kind.name}'),
                onTap: () => _select(kind),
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
    final (topic, index) = switch (kind) {
      SiteKind.guardian => ('defenses', 0),
      SiteKind.walker => ('defenses', 1),
      SiteKind.sentry => ('defenses', 2),
      SiteKind.core => ('patron', 2),
      SiteKind.titan => ('patron', 1),
      SiteKind.weak || SiteKind.medium || SiteKind.strong => ('camps', 0),
      SiteKind.vault => ('camps', 1),
      SiteKind.crate || SiteKind.reinforced => ('pickups', 0),
      SiteKind.statue => ('pickups', 1),
      SiteKind.bridge => ('pickups', 2),
      SiteKind.boss => ('midboss', 0),
      SiteKind.jump || SiteKind.rope || SiteKind.vent => ('transit', 2),
      SiteKind.delivery => ('urn', 2),
      _ => ('', 0),
    };
    final chapters = AtlasScope.read(context).api.wiki?.topics(WikiChapter.map);
    final note = chapters
        ?.where((a) => a.id == topic)
        .firstOrNull
        ?.parts
        .elementAtOrNull(index)
        ?.body;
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
                  FilledButton.tonalIcon(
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
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: SelectableText(
              note,
              style: context.type.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
                height: 1.55,
              ),
            ),
          ),
      ],
    );
  }
}
