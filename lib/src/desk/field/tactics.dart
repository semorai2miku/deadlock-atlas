import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/atlas/field_plan.dart';
import 'package:luma/src/desk/field/board.dart';
import 'package:luma/src/desk/field/labels.dart';
import 'package:luma/src/desk/field/layout.dart';
import 'package:luma/src/desk/report_widgets.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/step_slider.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class FieldTactics extends StatefulWidget {
  const FieldTactics(this.map, {super.key});
  final FieldMap map;
  @override
  State<FieldTactics> createState() => _FieldTacticsState();
}

class _FieldTacticsState extends State<FieldTactics> {
  final plan = FieldPlan();
  late final bases = widget.map.sites
      .where((p) => p.objective != null)
      .toList();
  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final desk = AtlasScope.of(context);
    final heroes = desk.heroes.keys.toList();
    plan.hero ??= heroes.firstOrNull;
    final mode = plan.tool;
    final help = switch (mode) {
      PlanTool.position => t.fieldPlaceHint,
      PlanTool.mark => t.fieldPinHint,
      PlanTool.route => t.fieldDrawHint,
      PlanTool.vision => t.fieldVisionNote,
      _ => null,
    };
    return FieldSplit(
      board: FieldBoard(
        map: widget.map,
        sites: bases,
        second: 0,
        plan: plan,
        onPlan: () => setState(() {}),
      ),
      panel: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FieldTitle(
            t.fieldPlan,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: const Key('field-undo'),
                  tooltip: t.fieldUndo,
                  icon: const Icon(Icons.undo_rounded, size: 20),
                  onPressed: plan.canUndo ? () => setState(plan.undo) : null,
                ),
                IconButton(
                  key: const Key('field-reset-plan'),
                  tooltip: t.fieldResetPlan,
                  icon: const Icon(Icons.delete_outline, size: 20),
                  onPressed: plan.current.empty
                      ? null
                      : () => setState(plan.reset),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 7,
            children: [
              for (final tool in PlanTool.values)
                FieldChoice(
                  t.planTool(tool),
                  key: ValueKey('plan-${tool.name}'),
                  icon: planIcon(tool),
                  active: tool == mode,
                  onPressed: () => setState(() {
                    plan.cancel();
                    plan.tool = tool;
                  }),
                ),
            ],
          ),
          const Divider(height: 26),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final team in [0, 1])
                ChoiceChip(
                  key: ValueKey('plan-team-$team'),
                  showCheckmark: false,
                  avatar: Icon(
                    Icons.circle_rounded,
                    color: teamColor(context, team),
                    size: 13,
                  ),
                  label: Text(sideName(context, team)),
                  selected: team == plan.team,
                  onSelected: (_) => setState(() {
                    plan.team = team;
                    if (plan.current.find(plan.hero) != null) {
                      plan.hero = heroes
                          .where((h) => plan.current.find(h) == null)
                          .firstOrNull;
                    }
                  }),
                ),
            ],
          ),
          if (heroes.isNotEmpty &&
              (mode == PlanTool.position || mode == PlanTool.vision)) ...[
            const SizedBox(height: 12),
            HeroChoice(
              value: plan.hero,
              ids: heroes,
              onChanged: (v) {
                setState(() {
                  plan.hero = v;
                  if (plan.current.find(v) case final player?) {
                    plan.select(player);
                  }
                });
              },
            ),
          ],
          if (help != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                help,
                style: context.type.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
          if (mode == PlanTool.vision) ...[
            const SizedBox(height: 16),
            _Adjustment(
              t.fieldVisionAngle,
              '${plan.angle.round()}°',
              StepSlider(
                control: const Key('plan-angle'),
                value: plan.angle,
                min: 30,
                max: 160,
                step: 2,
                onChanged: (value) => setState(() => plan.angle = value),
              ),
            ),
            _Adjustment(
              t.fieldVisionRange,
              plan.range.round().toString(),
              StepSlider(
                control: const Key('plan-range'),
                value: plan.range,
                min: 800,
                max: 6400,
                step: 100,
                onChanged: (value) => setState(() => plan.range = value),
              ),
            ),
          ],
          if (!plan.current.empty) ...[
            const Divider(height: 22),
            if (plan.current.heroes.isNotEmpty)
              FieldTitle(
                t.fieldSquad,
                trailing: Text(
                  '${plan.current.heroes.length} / 12',
                  style: context.type.labelMedium,
                ),
              ),
            for (final h in plan.current.heroes)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Material(
                  color: h.hero == plan.hero
                      ? context.colors.secondaryContainer
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    onTap: () => setState(() {
                      plan.select(h);
                      if (plan.tool != PlanTool.vision) {
                        plan.tool = PlanTool.position;
                      }
                    }),
                    borderRadius: BorderRadius.circular(14),
                    child: Row(
                      children: [
                        const SizedBox(width: 8),
                        Container(
                          width: 3,
                          height: 22,
                          color: teamColor(context, h.team),
                        ),
                        const SizedBox(width: 8),
                        HeroIcon(h.hero, size: 27),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            desk.heroName(h.hero),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          key: ValueKey('remove-plan-${h.hero}'),
                          tooltip: t.fieldRemoveHero,
                          icon: const Icon(Icons.clear, size: 16),
                          onPressed: () => setState(() => plan.remove(h.hero)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (plan.current.pins.isNotEmpty || plan.current.lines.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  '${t.fieldRoute}  ${plan.current.lines.length}     ${t.fieldMark}  ${plan.current.pins.length}',
                  style: context.type.labelLarge,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _Adjustment extends StatelessWidget {
  const _Adjustment(this.name, this.value, this.slider);
  final String name;
  final String value;
  final Widget slider;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        children: [
          Expanded(child: Text(name)),
          Text(
            value,
            style: context.type.labelLarge?.copyWith(
              color: context.colors.primary,
            ),
          ),
        ],
      ),
      slider,
    ],
  );
}
