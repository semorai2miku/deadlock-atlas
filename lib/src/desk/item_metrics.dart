import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:material_ui/material_ui.dart';

/// 一项独占一行，多项并排时上下对齐数值和单位。长文案和窄窗口可以自然换行。
class ItemMetrics extends StatelessWidget {
  const ItemMetrics(this.lines, this.accent, {super.key});
  final List<PropertyLine> lines;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, bounds) {
        final available = bounds.maxWidth;
        final pair = available >= 324 * scale;
        final result = <Widget>[];
        for (var i = 0; i < lines.length;) {
          final first = lines[i++];
          final two =
              pair && i < lines.length && _short(first) && _short(lines[i]);
          if (result.isNotEmpty) result.add(const SizedBox(height: 7));
          if (two) {
            result.add(
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _Metric(first, accent, stacked: true)),
                  const SizedBox(width: 8),
                  Expanded(child: _Metric(lines[i++], accent, stacked: true)),
                ],
              ),
            );
          } else {
            result.add(
              _Metric(
                first,
                accent,
                stacked: available / scale < 250 || first.value.length > 16,
              ),
            );
          }
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: result,
        );
      },
    );
  }

  static bool _short(PropertyLine line) =>
      line.label.length <= 10 && line.value.length <= 9 && line.detail.isEmpty;
}

class _Metric extends StatelessWidget {
  const _Metric(this.line, this.accent, {required this.stacked});
  final PropertyLine line;
  final Color accent;
  final bool stacked;
  @override
  Widget build(BuildContext context) {
    final label = Text(
      line.label,
      style: context.type.bodyMedium?.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    );
    final value = Text(
      line.value,
      style: context.type.titleMedium?.copyWith(
        fontSize: stacked ? 21 : 18,
        color: accent,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.luma.inset,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (stacked) ...[
              label,
              const SizedBox(height: 4),
              value,
            ] else
              Row(
                children: [
                  Expanded(child: label),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: value,
                    ),
                  ),
                ],
              ),
            if (line.detail.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                line.detail,
                style: context.type.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
