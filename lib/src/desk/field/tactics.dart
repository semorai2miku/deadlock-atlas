import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/atlas/field_plan.dart';
import 'package:luma/src/desk/field/board.dart';
import 'package:luma/src/desk/field/labels.dart';
import 'package:luma/src/desk/field/layout.dart';
import 'package:luma/src/desk/report_widgets.dart';
import 'package:luma/src/desk/state.dart';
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
                  onPressed: () => setState(() => plan.toggle(tool)),
                ),
            ],
          ),
          if (mode != null) ...[
            const Divider(height: 24),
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
                      if (team == plan.team) return;
                      plan.select(null);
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
            if (heroes.isNotEmpty && mode == PlanTool.position) ...[
              const SizedBox(height: 12),
              HeroChoice(
                value: plan.hero,
                ids: heroes,
                onChanged: (v) {
                  setState(() {
                    plan.hero = v;
                    plan.select(plan.current.find(v));
                  });
                },
              ),
            ],
          ],
          if (!plan.current.empty) ...[
            const Divider(height: 24),
            FieldTitle(t.fieldSteps),
            for (final (i, step) in plan.current.steps.indexed)
              _StepRow(
                step: step,
                number: i + 1,
                selected: step.id == plan.selected,
                onSelect: () => setState(
                  () => plan.select(
                    step.id == plan.selected && mode == null ? null : step,
                    cursor: true,
                  ),
                ),
                onRemove: () => setState(() => plan.remove(step.id)),
              ),
          ],
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.step,
    required this.number,
    required this.selected,
    required this.onSelect,
    required this.onRemove,
  });

  final PlanStep step;
  final int number;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final team = teamColor(context, step.team);
    final t = context.l10n;
    final label = switch (step) {
      PlanHero(:final hero) => AtlasScope.read(context).heroName(hero),
      PlanLine() => t.fieldRoute,
      PlanPin() => t.fieldMark,
    };
    final icon = switch (step) {
      PlanHero(:final hero) => HeroIcon(hero, size: 25),
      PlanLine() => Icon(planIcon(PlanTool.route), color: team, size: 20),
      PlanPin() => Icon(planIcon(PlanTool.mark), color: team, size: 20),
    };
    final radius = BorderRadius.circular(12);
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Semantics(
        selected: selected,
        label: sideName(context, step.team),
        child: Material(
          color: selected
              ? context.colors.secondaryContainer
              : Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            key: ValueKey('plan-step-${step.id}'),
            borderRadius: radius,
            onTap: onSelect,
            child: Row(
              children: [
                const SizedBox(width: 8),
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: team.withValues(alpha: .15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: FittedBox(
                    child: Text(
                      '$number',
                      style: context.type.labelLarge?.copyWith(
                        color: team,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(width: 26, child: icon),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  key: ValueKey('remove-plan-${step.id}'),
                  tooltip: '${t.delete} · $label $number',
                  icon: const Icon(Icons.close_rounded, size: 17),
                  onPressed: onRemove,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
