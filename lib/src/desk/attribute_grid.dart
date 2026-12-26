import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:material_ui/material_ui.dart';

/// 图鉴的基础值、技能属性和模式修正共用这一种读数格式。
class AttributeGrid extends StatelessWidget {
  const AttributeGrid(
    this.lines, {
    this.minWidth = 155,
    this.dense = false,
    super.key,
  });
  final List<PropertyLine> lines;
  final double minWidth;
  final bool dense;
  @override
  Widget build(BuildContext context) {
    if (lines.isEmpty) return const SizedBox.shrink();
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, box) {
        final columns = (box.maxWidth / (minWidth * scale)).floor().clamp(1, 6);
        final width = (box.maxWidth - (columns - 1) * 8) / columns;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final line in lines)
              SizedBox(
                width: width,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.luma.inset,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: dense ? 5 : 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (line.label.isNotEmpty)
                          Text(line.label, style: context.type.bodySmall),
                        SizedBox(height: dense ? 1 : 3),
                        Text(
                          line.value,
                          style: context.type.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (line.detail.isNotEmpty)
                          Text(
                            line.detail,
                            style: context.type.bodySmall?.copyWith(
                              color: context.colors.primary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class SkillBonuses extends StatelessWidget {
  const SkillBonuses(this.skill, {super.key});
  final ItemEntry skill;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (tier, bonuses) in skill.skillLevels.take(3).indexed)
        if (bonuses.isNotEmpty) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 72,
                child: Text(
                  '${const [1, 2, 5][tier]} 点升级',
                  style: context.type.labelLarge?.copyWith(
                    color: context.colors.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  bonuses
                      .map((p) => '${p.label} ${p.value}'.trim())
                      .join('  ·  '),
                ),
              ),
            ],
          ),
        ],
    ],
  );
}
