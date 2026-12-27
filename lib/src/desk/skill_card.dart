import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/atlas/wiki_stats.dart';
import 'package:luma/src/desk/attribute_grid.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/desk/wiki_content.dart';
import 'package:luma/src/desk/wiki_metrics.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class SkillCard extends StatelessWidget {
  const SkillCard(this.skill, this.number, this.article, {super.key});
  final ItemEntry skill;
  final int? number;
  final WikiPage? article;

  @override
  Widget build(BuildContext context) {
    final notes = article?.notes ?? const <String>[];
    final data = SkillReadings(skill, article);
    final rail = notes.isEmpty && data.extra.isEmpty
        ? null
        : WikiNotes(
            notes: notes,
            extra: data.extra.isEmpty
                ? null
                : _Extra(
                    data.extra,
                    key: PageStorageKey(('skill-extra', skill.key)),
                  ),
          );
    final content = WikiColumns(
      main: _SkillContent(
        skill,
        data,
        number: number,
        summary: article?.summary ?? '',
      ),
      aside: rail,
    );
    return number == null ? content : LumaPanel(child: content);
  }
}

class _SkillContent extends StatelessWidget {
  const _SkillContent(
    this.skill,
    this.data, {
    this.number,
    required this.summary,
  });
  final String summary;
  final ItemEntry skill;
  final SkillReadings data;
  final int? number;
  @override
  Widget build(BuildContext context) {
    final effects = {skill.description, ...skill.effects}..remove('');
    if (effects.isEmpty && summary.isNotEmpty) effects.add(summary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (number != null)
          Row(
            children: [
              ItemIcon(skill, size: 50, radius: 12),
              const SizedBox(width: 13),
              Expanded(
                child: Text(
                  skill.name,
                  style: context.type.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: context.luma.inset,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: context.luma.line),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 4,
                    horizontal: 10,
                  ),
                  child: Text(
                    '$number',
                    semanticsLabel: context.l10n.skillName(number!),
                    style: context.type.titleSmall?.copyWith(
                      color: context.colors.onSurfaceVariant,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        if (data.headers.isNotEmpty) ...[
          if (number != null) const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 7,
            children: [for (final line in data.headers) _Timing(line)],
          ),
        ],
        for (final (i, text) in effects.indexed) ...[
          SizedBox(height: i == 0 ? 14 : 8),
          WikiEffectText(text),
        ],
        if (data.values.isNotEmpty) ...[
          const SizedBox(height: 16),
          WikiValues(data.values),
        ],
        SkillBonuses(skill),
      ],
    );
  }
}

class _Timing extends StatelessWidget {
  const _Timing(this.line);
  final WikiMetric line;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.onSurfaceVariant;
    final icon = switch (line.key) {
      'AbilityCooldown' => Icons.timer_outlined,
      'AbilityCooldownBetweenCharge' => Icons.update_rounded,
      'AbilityCharges' => Icons.bolt_rounded,
      'AbilityCastRange' => Icons.straighten_rounded,
      'AbilityChannelTime' || 'AbilityCastDelay' => Icons.hourglass_top_rounded,
      _ => null,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.luma.inset,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                line.label,
                style: context.type.labelMedium?.copyWith(color: color),
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                line.value,
                style: context.type.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Extra extends StatelessWidget {
  const _Extra(this.lines, {super.key});
  final List<PropertyLine> lines;
  @override
  Widget build(BuildContext context) {
    if (lines.length <= 3) {
      return Column(
        children: [
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      line.label,
                      style: context.type.bodyMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        [
                          line.value,
                          if (line.detail.isNotEmpty) line.detail,
                        ].join('\n'),
                        textAlign: TextAlign.right,
                        style: context.type.labelLarge,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }
    return ExpansionTile(
      title: Text(context.l10n.moreAttributes),
      tilePadding: EdgeInsets.zero,
      shape: const Border(),
      collapsedShape: const Border(),
      children: [AttributeGrid(lines, minWidth: 136, dense: true)],
    );
  }
}
