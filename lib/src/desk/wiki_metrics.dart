import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/atlas/wiki_examples.dart';
import 'package:luma/src/desk/item_visuals.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// 每行至多三个读数，只对这一行求等高。窄屏或大字号时自动减少列数。
class _CardRows extends StatelessWidget {
  const _CardRows(this.cells, {this.upgrades = false});
  final List<Widget> cells;
  final bool upgrades;

  @override
  Widget build(BuildContext context) {
    if (cells.isEmpty) return const SizedBox.shrink();
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth / scale;
        var columns = (width / (upgrades ? 134 : 118)).floor().clamp(1, 3);
        if (columns == 3 && cells.length == 4) columns = 2;
        if (upgrades && columns < cells.length) columns = 1;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var start = 0; start < cells.length; start += columns) ...[
              if (start != 0) const SizedBox(height: 8),
              if (start == cells.length - 1 || columns == 1)
                cells[start]
              else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (
                        var i = start;
                        i < start + columns && i < cells.length;
                        i++
                      ) ...[
                        if (i > start) const SizedBox(width: 8),
                        Expanded(child: cells[i]),
                      ],
                    ],
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

class WikiValues extends StatelessWidget {
  const WikiValues(this.values, {this.accent, super.key});
  final List<WikiMetric> values;
  final Color? accent;

  @override
  Widget build(BuildContext context) => _CardRows([
    for (final value in values) _ValueTile(value, accent: accent),
  ]);
}

class _ValueTile extends StatelessWidget {
  const _ValueTile(this.line, {this.accent});
  final WikiMetric line;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final color = switch (line.tone) {
      MetricTone.weapon => itemTone(context, '武器'),
      MetricTone.spirit => itemTone(context, '元灵'),
      MetricTone.vitality => itemTone(context, '活力'),
      MetricTone.neutral => accent ?? context.colors.onSurface,
    };
    final neutral = line.tone == MetricTone.neutral && accent == null;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: neutral
              ? context.luma.line.withValues(alpha: .45)
              : color.withValues(alpha: .21),
        ),
        color: neutral
            ? context.luma.inset
            : Color.alphaBlend(
                color.withValues(alpha: .085),
                context.luma.panel,
              ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              line.value,
              textAlign: TextAlign.center,
              style: context.type.titleLarge?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 3),
            Text(
              line.label,
              textAlign: TextAlign.center,
              style: context.type.bodyMedium,
            ),
            if (line.detail.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                line.detail,
                textAlign: TextAlign.center,
                style: context.type.labelMedium?.copyWith(color: color),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class SkillBonuses extends StatelessWidget {
  const SkillBonuses(this.skill, {super.key});
  final ItemEntry skill;

  @override
  Widget build(BuildContext context) {
    if (!skill.skillLevels.any((level) => level.isNotEmpty)) {
      return const SizedBox.shrink();
    }
    final color = itemTone(context, '元灵');
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: _CardRows([
        for (final (tier, lines) in skill.skillLevels.take(3).indexed)
          if (lines.isNotEmpty)
            DecoratedBox(
              decoration: BoxDecoration(
                color: context.luma.inset,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .12),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(11),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.diamond_outlined, color: color, size: 16),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              context.l10n.apUpgrade(
                                WikiExamples.pointCosts[tier],
                              ),
                              style: context.type.labelLarge?.copyWith(
                                color: color,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 11,
                    ),
                    child: Text(
                      lines
                          .map((p) => '${p.label} ${p.value}'.trim())
                          .join('\n'),
                      textAlign: TextAlign.center,
                      style: context.type.bodyMedium?.copyWith(
                        height: 1.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
      ], upgrades: true),
    );
  }
}
