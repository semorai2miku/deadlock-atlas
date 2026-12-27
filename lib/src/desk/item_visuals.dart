import 'package:luma/luma_ui.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// 三类物品在目录、详情和合成关系中使用相同的颜色和符号。
Color itemTone(BuildContext context, String category) {
  final dark = context.colors.brightness == Brightness.dark;
  return switch (category) {
    '武器' => dark ? const Color(0xffffb66c) : const Color(0xff99500b),
    '元灵' => dark ? const Color(0xffcca7ff) : const Color(0xff7041a6),
    '活力' => dark ? const Color(0xff89deb0) : const Color(0xff146c47),
    _ => context.colors.primary,
  };
}

IconData categoryIcon(String category) => switch (category) {
  '武器' => Icons.gps_fixed_rounded,
  '元灵' => Icons.auto_awesome_rounded,
  '活力' => Icons.favorite_border_rounded,
  _ => Icons.layers_outlined,
};

class SoulPrice extends StatelessWidget {
  const SoulPrice(this.cost, {super.key});
  final int cost;

  @override
  Widget build(BuildContext context) {
    final dark = context.colors.brightness == Brightness.dark;
    final color = dark ? const Color(0xff77dfd5) : const Color(0xff006e68);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.local_fire_department_rounded, size: 18, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              amount(cost),
              style: context.type.titleSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          context.l10n.soulsUnit,
          style: context.type.labelMedium?.copyWith(color: color),
        ),
      ],
    );
  }
}
