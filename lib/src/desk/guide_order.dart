import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// Keep unlocks and upgrades interleaved, as they are in the game.
class GuideOrder extends StatelessWidget {
  const GuideOrder({
    required this.hero,
    required this.catalog,
    required this.steps,
    required this.legacy,
    required this.onChanged,
    super.key,
  });
  final HeroEntry? hero;
  final ItemCatalog catalog;
  final List<GuideStep> steps;
  final bool legacy;
  final ValueChanged<List<GuideStep>>? onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final skills = [
      for (final name in hero?.skills ?? const <String>[])
        if (catalog.byName[name] case final item? when item.isAbility) item,
    ];
    if (skills.isEmpty && !legacy && steps.isEmpty) {
      return const SizedBox.shrink();
    }
    final enabled = onChanged != null;
    return LumaPanel(
      title: t.abilityOrder,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: t.undo,
            onPressed: !enabled || steps.isEmpty
                ? null
                : () => onChanged!(steps.take(steps.length - 1).toList()),
            icon: const Icon(Icons.undo_rounded),
          ),
          IconButton(
            tooltip: t.resetOrder,
            onPressed: !enabled || (!legacy && steps.isEmpty)
                ? null
                : () async {
                    if (await ask(
                          context,
                          t.resetOrder,
                          t.resetOrderQuestion,
                          t.reset,
                        ) &&
                        context.mounted) {
                      onChanged!(const []);
                    }
                  },
            icon: const Icon(Icons.restart_alt_rounded),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (legacy)
            Text(t.legacyOrder)
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final skill in skills) _button(context, skill)],
            ),
          if (steps.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (n, step) in steps.indexed) _step(context, n, step),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _button(BuildContext context, ItemEntry skill) {
    final sequence = steps
        .where((s) => s.skill == skill.id)
        .map((s) => s.cost)
        .toSet();
    final next = const [
      0,
      1,
      2,
      5,
    ].where((c) => !sequence.contains(c)).firstOrNull;
    final enabled = next != null && onChanged != null && steps.length < 16;
    return FilledButton.tonalIcon(
      key: ValueKey('skill-step-${skill.id}'),
      onPressed: enabled
          ? () => onChanged!([...steps, (skill: skill.id, cost: next)])
          : null,
      icon: ItemIcon(skill, size: 30, radius: 8),
      label: Text(
        next == null
            ? '${skill.name} ✓'
            : next == 0
            ? context.l10n.skillStep(skill.name)
            : context.l10n.upgradeStep(skill.name, next),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _step(BuildContext context, int index, GuideStep step) {
    final item = catalog.byId[step.skill];
    final name = item?.name ?? '#${step.skill}';
    final title = step.cost == 0
        ? context.l10n.skillStep(name)
        : context.l10n.upgradeStep(name, step.cost);
    return Tooltip(
      message: context.l10n.orderStep(index + 1, title),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.luma.inset,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            children: [
              ItemIcon(item, size: 35, radius: 8),
              const SizedBox(height: 4),
              if (step.cost == 0)
                const Icon(Icons.lock_open_rounded, size: 15)
              else
                Text('+${step.cost}', style: context.type.labelSmall),
            ],
          ),
        ),
      ),
    );
  }
}
