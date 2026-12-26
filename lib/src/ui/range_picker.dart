import 'package:luma/src/ui/responsive.dart';
import 'package:luma/src/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

/// 离散选项的闭区间。端点可以重合，每次调整仅向父组件报告下标。
class LumaRangePicker extends StatelessWidget {
  const LumaRangePicker({
    required this.count,
    required this.start,
    required this.end,
    required this.label,
    required this.onChanged,
    this.startLabel = '下限',
    this.endLabel = '上限',
    this.icon,
    super.key,
  }) : assert(count >= 2),
       assert(start >= 0 && start <= end && end < count);

  final int count;
  final int start;
  final int end;
  final String startLabel;
  final String endLabel;
  final String Function(int index) label;
  final Widget Function(int index)? icon;
  final void Function(int start, int end) onChanged;

  @override
  Widget build(BuildContext context) {
    Widget endpoint(bool lower, bool compact) {
      final index = lower ? start : end;
      final title = lower ? startLabel : endLabel;
      final leading = icon?.call(index);
      final name = label(index);
      final value = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: context.type.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          Text(
            name,
            style: context.type.titleSmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      );
      Widget adjust(int delta) {
        final next = index + delta;
        final allowed = lower
            ? next >= 0 && next <= end
            : next >= start && next < count;
        return IconButton(
          tooltip: '${delta > 0 ? '提高' : '降低'}$title',
          visualDensity: VisualDensity.compact,
          icon: Icon(
            delta > 0 ? Icons.add_rounded : Icons.remove_rounded,
            size: 18,
          ),
          onPressed: allowed
              ? () => onChanged(lower ? next : start, lower ? end : next)
              : null,
        );
      }

      return DecoratedBox(
        decoration: BoxDecoration(
          color: context.luma.inset,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: compact
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    value,
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [adjust(-1), adjust(1)],
                    ),
                  ],
                )
              : Row(
                  children: [
                    adjust(-1),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (leading != null) ...[
                            leading,
                            const SizedBox(width: 7),
                          ],
                          Flexible(child: value),
                        ],
                      ),
                    ),
                    adjust(1),
                  ],
                ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LumaResponsive(
          select: (width) => width < 430,
          builder: (compact) => Row(
            children: [
              Expanded(child: endpoint(true, compact)),
              const SizedBox(width: 10),
              Expanded(child: endpoint(false, compact)),
            ],
          ),
        ),
        const SizedBox(height: 6),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            minThumbSeparation: 0,
            trackHeight: 5,
            activeTickMarkColor: Colors.transparent,
            inactiveTickMarkColor: Colors.transparent,
          ),
          child: RangeSlider(
            values: RangeValues(start.toDouble(), end.toDouble()),
            max: (count - 1).toDouble(),
            divisions: count - 1,
            labels: RangeLabels(label(start), label(end)),
            semanticFormatterCallback: (v) => label(v.round()),
            onChanged: (range) =>
                onChanged(range.start.round(), range.end.round()),
          ),
        ),
      ],
    );
  }
}
