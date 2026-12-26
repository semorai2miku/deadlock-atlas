import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

class PeriodChoice extends StatelessWidget {
  const PeriodChoice(this.period, this.onChanged, {super.key});
  final SampleWindow period;
  final ValueChanged<SampleWindow> onChanged;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: '按 UTC 自然日统计，包含今天',
    child: DropdownButton<int>(
      key: const Key('sample-days'),
      value: period.days,
      borderRadius: BorderRadius.circular(14),
      underline: const SizedBox.shrink(),
      items: const [
        DropdownMenuItem(value: 7, child: Text('近 7 天')),
        DropdownMenuItem(value: 30, child: Text('近 30 天')),
      ],
      onChanged: (days) {
        if (days != null && days != period.days) {
          onChanged(SampleWindow(days: days));
        }
      },
    ),
  );
}

extension MetricLabel on HeroOrder {
  String get label => switch (this) {
    HeroOrder.winRate => '胜率',
    HeroOrder.matches => '出场次数',
    HeroOrder.kda => 'KDA',
    HeroOrder.damage => '场均伤害',
    HeroOrder.souls => '场均经济',
  };

  String format(HeroSample row) => switch (this) {
    HeroOrder.winRate => row.results.percentage,
    HeroOrder.matches => amount(row.results.total),
    HeroOrder.kda => row.kda?.toStringAsFixed(2) ?? '—',
    HeroOrder.damage => amount(row.averageDamage),
    HeroOrder.souls => amount(row.averageSouls),
  };
}

class HeroStanding extends StatelessWidget {
  const HeroStanding(
    this.sample, {
    required this.index,
    required this.onTap,
    this.selected = false,
    this.order = HeroOrder.winRate,
    super.key,
  });
  final HeroSample sample;
  final int index;
  final bool selected;
  final HeroOrder order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final winRate = sample.results.winRate;
    final tint = winRate == null
        ? context.colors.onSurfaceVariant
        : winRate >= 50
        ? winColor(context)
        : lossColor(context);
    return Material(
      color: selected ? context.luma.selection : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 9),
          child: Row(
            children: [
              SizedBox(
                width: 25,
                child: Text(
                  two(index + 1),
                  style: context.type.labelMedium?.copyWith(
                    color: index < 3
                        ? context.colors.primary
                        : context.colors.onSurfaceVariant,
                  ),
                ),
              ),
              HeroIcon(sample.hero, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AtlasScope.of(context).heroName(sample.hero),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.type.titleSmall,
                    ),
                    Text(
                      order == HeroOrder.matches
                          ? '胜率 ${sample.results.percentage}'
                          : '${amount(sample.results.total)} 场',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.type.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    order.format(sample),
                    style: context.type.titleMedium?.copyWith(
                      color: order == HeroOrder.winRate
                          ? tint
                          : context.colors.onSurface,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (order == HeroOrder.winRate && winRate != null) ...[
                    const SizedBox(height: 5),
                    SizedBox(
                      width: 58,
                      child: LinearProgressIndicator(
                        value: winRate / 100,
                        minHeight: 4,
                        color: tint,
                        backgroundColor: context.luma.line,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
