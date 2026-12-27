import 'dart:math';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/desk/field/labels.dart';
import 'package:luma/src/desk/field/markers.dart';
import 'package:luma/src/desk/field/projection.dart';
import 'package:luma/src/desk/field/source.dart';
import 'package:luma/src/desk/field/terrain.dart';
import 'package:luma/src/desk/lesson/elements.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class MapDiagram extends StatefulWidget {
  const MapDiagram(this.topic, {super.key});
  final String topic;
  @override
  State<MapDiagram> createState() => _MapDiagramState();
}

class _MapDiagramState extends State<MapDiagram> {
  int? _chosen;
  static const groups = {
    'defenses': [SiteKind.guardian, SiteKind.walker, SiteKind.sentry],
    'patron': [SiteKind.titan, SiteKind.core],
    'transit': [SiteKind.portal, SiteKind.jump, SiteKind.rope],
    'camps': [SiteKind.weak, SiteKind.medium, SiteKind.strong, SiteKind.vault],
    'pickups': [
      SiteKind.bridge,
      SiteKind.statue,
      SiteKind.reinforced,
      SiteKind.crate,
    ],
    'urn': [SiteKind.urn, SiteKind.delivery],
    'rift': [SiteKind.rift],
    'midboss': [SiteKind.boss],
  };

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final kinds = groups[widget.topic];
    final lanes = widget.topic == 'lanes';
    final selection = _chosen;
    final kind = selection == null ? null : kinds?.elementAtOrNull(selection);
    final lane = selection == null || !lanes ? null : Lane.values[selection];

    Widget chip(int? i, Color? color, String label) {
      final active = i == selection;
      return FilterChip(
        key: ValueKey('diagram-${i ?? 'all'}'),
        selected: active,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        avatar: color == null
            ? null
            : Icon(Icons.circle, size: 13, color: color),
        label: Text(label),
        onSelected: (_) => setState(() => _chosen = active ? null : i),
      );
    }

    return FieldSource(
      builder: (map) {
        final sites = map.sites
            .where(
              (s) => kind != null
                  ? s.kind == kind
                  : kinds?.contains(s.kind) == true,
            )
            .toList();
        final focus = kind ?? (kinds?.length == 1 ? kinds!.first : null);
        final clock = map.timers[focus];
        return ExamplePanel(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: LayoutBuilder(
                builder: (context, box) {
                  final size = Size(box.maxWidth, min(box.maxWidth, 279.0));
                  final lens = FieldLens(size, map.radius);
                  return RepaintBoundary(
                    child: SizedBox.fromSize(
                      size: size,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CustomPaint(painter: TerrainPainter(map, lens)),
                          CustomPaint(
                            painter: LanePainter(map, lens, lane: lane),
                          ),
                          CustomPaint(
                            painter: SitePainter(
                              sites: sites,
                              lens: lens,
                              second: 0,
                              selected: sites.length == 1 ? sites.first : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (lanes || (kinds?.length ?? 0) > 1)
                  chip(null, null, t.sectionFilterAll),
                if (lanes)
                  for (final route in Lane.values)
                    chip(
                      route.index,
                      laneColor(route),
                      [t.yellow, t.blue, t.green][route.index],
                    )
                else if (kinds != null)
                  for (final (i, k) in kinds.indexed)
                    if (kinds.length == 1)
                      Row(
                        children: [
                          Icon(Icons.circle, size: 12, color: siteColor(k)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              t.site(k),
                              style: context.type.titleSmall,
                            ),
                          ),
                        ],
                      )
                    else
                      chip(i, siteColor(k), t.site(k)),
              ],
            ),
            if (clock != null) ...[
              const SizedBox(height: 6),
              if (focus == SiteKind.rift)
                Text(t.wikiRiftWindow)
              else ...[
                if (clock.first > 0)
                  ExampleResult(t.fieldFirst, durationText(clock.first)),
                ExampleResult(
                  focus!.respawnsOnClear ? t.fieldRespawn : t.fieldCycle,
                  durationText(clock.interval),
                ),
              ],
            ],
          ],
        );
      },
    );
  }
}
