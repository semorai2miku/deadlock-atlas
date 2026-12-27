import 'dart:math' as math;

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/loadout.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// 每行是英雄技能栏中的一个技能，每列是按对局记录排序的一次解锁或升级。
class LoadoutSkills extends StatelessWidget {
  const LoadoutSkills({
    required this.entries,
    required this.steps,
    required this.frame,
    required this.onSeek,
    super.key,
  });
  final List<ItemEntry> entries;
  final List<LoadoutEvent> steps;
  final LoadoutFrame frame;
  final ValueChanged<int> onSeek;

  @override
  Widget build(BuildContext context) {
    final violet = context.colors.brightness == Brightness.dark
        ? const Color(0xffd3afff)
        : const Color(0xff7944b3);
    final accent = context.colors.primary;
    Widget legend(String label, Color color) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.diamond_rounded, size: 13, color: color),
        const SizedBox(width: 4),
        Text(label, style: context.type.bodySmall),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 14,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(context.l10n.abilityOrder, style: context.type.titleSmall),
            legend(context.l10n.unlock, violet),
            legend(context.l10n.upgrade, accent),
          ],
        ),
        const SizedBox(height: 8),
        if (steps.isEmpty)
          Text(context.l10n.noSkillLog, style: context.type.bodySmall)
        else
          LayoutBuilder(
            builder: (context, limits) {
              final scale = (MediaQuery.textScalerOf(context).scale(14) / 14)
                  .clamp(1.0, 2.0);
              // 预留标准 4 × 4 顺序。窄窗口或额外技能记录允许水平滚动。
              final cols = math.max(steps.length, 16);
              final width = math.max(
                limits.maxWidth,
                40 + 46 * scale + cols * 21.0,
              );
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                primary: false,
                child: SizedBox(
                  width: width,
                  child: Column(
                    children: [
                      for (final (row, skill) in entries.indexed)
                        Container(
                          key: ValueKey('skill-track-${skill.id}'),
                          height: 35 * scale,
                          color: row.isEven ? context.luma.inset : null,
                          child: Row(
                            children: [
                              SizedBox(
                                width: 38,
                                child: Center(
                                  child: Tooltip(
                                    message: skill.name,
                                    child: ItemIcon(skill, size: 28, radius: 6),
                                  ),
                                ),
                              ),
                              for (final (column, step) in steps.indexed)
                                Expanded(
                                  child: step.id != skill.id
                                      ? const SizedBox.shrink()
                                      : _Point(
                                          key: ValueKey('skill-step-$column'),
                                          title: skill.name,
                                          change: step,
                                          color: step.type == ChangeType.unlock
                                              ? violet
                                              : accent,
                                          reached: step.time <= frame.time,
                                          onSeek: onSeek,
                                        ),
                                ),
                              if (cols > steps.length)
                                Spacer(flex: cols - steps.length),
                              SizedBox(
                                width: 46 * scale,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    key: ValueKey('skill-progress-${skill.id}'),
                                    switch (frame.levels[skill.id]) {
                                      null => '—',
                                      0 => context.l10n.unlock,
                                      final value => '+$value',
                                    },
                                    style: context.type.labelMedium?.copyWith(
                                      color: frame.levels.containsKey(skill.id)
                                          ? accent
                                          : context.colors.onSurfaceVariant,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({
    required this.title,
    required this.change,
    required this.color,
    required this.reached,
    required this.onSeek,
    super.key,
  });
  final String title;
  final LoadoutEvent change;
  final Color color;
  final bool reached;
  final ValueChanged<int> onSeek;

  @override
  Widget build(BuildContext context) {
    final unlock = change.type == ChangeType.unlock;
    final label =
        '${durationText(change.time)}  $title · ${unlock ? context.l10n.unlock : context.l10n.upgrade}';
    return Tooltip(
      message: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => onSeek(change.time),
        child: Center(
          child: Stack(
            alignment: Alignment.center,
            children: [
              Transform.rotate(
                angle: math.pi / 4,
                child: Container(
                  width: 13,
                  height: 13,
                  decoration: BoxDecoration(
                    color: reached
                        ? color
                        : context.colors.outlineVariant.withValues(alpha: .55),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              Icon(
                Icons.bolt_rounded,
                size: 14,
                color: reached
                    ? context.colors.surface
                    : context.colors.onSurfaceVariant.withValues(alpha: .65),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
