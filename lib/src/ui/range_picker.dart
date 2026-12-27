import 'package:luma/src/l10n/strings.dart';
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
    this.startLabel,
    this.endLabel,
    this.icon,
    super.key,
  }) : assert(count >= 2),
       assert(start >= 0 && start <= end && end < count);

  final int count;
  final int start;
  final int end;
  final String? startLabel;
  final String? endLabel;
  final String Function(int index) label;
  final Widget Function(int index)? icon;
  final void Function(int start, int end) onChanged;

  @override
  Widget build(BuildContext context) {
    Widget endpoint(bool lower, bool compact) {
      final index = lower ? start : end;
      final title = lower
          ? startLabel ?? context.l10n.lowerBound
          : endLabel ?? context.l10n.upperBound;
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
          tooltip:
              '${delta > 0 ? context.l10n.raise : context.l10n.lower}$title',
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
        RepaintBoundary(
          child: _RangeTrack(
            start: start,
            end: end,
            count: count,
            label: label,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

/// 离散 RangeSlider 每次换档都会启动一段位置动画，快速折返时会追着旧坐标跑。
/// 拖动时直接跟随指针，只有跨档才通知外层；松手后吸附到选中的整数位置。
class _RangeTrack extends StatefulWidget {
  const _RangeTrack({
    required this.start,
    required this.end,
    required this.count,
    required this.label,
    required this.onChanged,
  });
  final int start;
  final int end;
  final int count;
  final String Function(int) label;
  final void Function(int, int) onChanged;

  @override
  State<_RangeTrack> createState() => _RangeTrackState();
}

class _RangeTrackState extends State<_RangeTrack> {
  RangeValues? _drag;

  RangeValues get _values =>
      _drag ?? RangeValues(widget.start.toDouble(), widget.end.toDouble());

  @override
  void didUpdateWidget(_RangeTrack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.count != oldWidget.count ||
        widget.start != _values.start.round() ||
        widget.end != _values.end.round()) {
      _drag = null;
    }
  }

  void _update(RangeValues value) {
    final previous = _values;
    final start = value.start.round();
    final end = value.end.round();
    if (_drag != null) setState(() => _drag = value);
    if (start != previous.start.round() || end != previous.end.round()) {
      widget.onChanged(start, end);
    }
  }

  @override
  Widget build(BuildContext context) => SliderTheme(
    data: SliderTheme.of(context).copyWith(
      minThumbSeparation: 0,
      trackHeight: 5,
      showValueIndicator: ShowValueIndicator.never,
    ),
    child: RangeSlider(
      values: _values,
      max: (widget.count - 1).toDouble(),
      semanticFormatterCallback: (v) => widget.label(v.round()),
      onChangeStart: (v) => _drag = v,
      onChanged: _update,
      onChangeEnd: (_) => setState(() => _drag = null),
    ),
  );
}
