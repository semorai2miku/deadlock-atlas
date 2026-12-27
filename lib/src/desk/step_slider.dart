import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 拖动时轨道跟随原始指针，业务值按步长变化。松手后对齐到最近的刻度。
class StepSlider extends StatefulWidget {
  const StepSlider({
    required this.control,
    required this.value,
    required this.max,
    required this.onChanged,
    this.min = 0,
    this.step = 1,
    this.format,
    super.key,
  }) : assert(step > 0 && max > min);

  final Key control;
  final double value;
  final double min;
  final double max;
  final double step;
  final ValueChanged<double> onChanged;
  final String Function(double)? format;

  @override
  State<StepSlider> createState() => _StepSliderState();
}

class _StepSliderState extends State<StepSlider> {
  double? _dragValue;
  double? _lastStep;
  double _snap(double raw) {
    final tick = ((raw - widget.min) / widget.step).round();
    return (widget.min + tick * widget.step).clamp(widget.min, widget.max);
  }

  static const _arrows = [
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
  ];

  void _update(double raw) {
    // 连续模式下，键盘仍按原来的一个逻辑刻度调整。
    if (HardwareKeyboard.instance.logicalKeysPressed.any(_arrows.contains)) {
      final delta = (raw - widget.value).sign;
      raw = _snap(widget.value + delta * widget.step);
    }
    if (_dragValue != raw) setState(() => _dragValue = raw);
    final tick = _snap(raw);
    // 同一帧可能收到了多次指针事件，不能只与上一帧的 widget.value 比较。
    if (tick == (_lastStep ?? widget.value)) return;
    _lastStep = tick;
    widget.onChanged(tick);
  }

  void _finish(double raw) {
    // 同一帧内又滑回起点时，Slider 可能省略最后一次 onChanged。
    if (!HardwareKeyboard.instance.logicalKeysPressed.any(_arrows.contains)) {
      final tick = _snap(raw);
      if (tick != (_lastStep ?? widget.value)) widget.onChanged(tick);
    }
    _lastStep = null;
    if (_dragValue != null) setState(() => _dragValue = null);
  }

  @override
  Widget build(BuildContext context) {
    final format = widget.format;
    return RepaintBoundary(
      child: Slider(
        key: widget.control,
        min: widget.min,
        max: widget.max,
        value: (_dragValue ?? widget.value).clamp(widget.min, widget.max),
        showValueIndicator: ShowValueIndicator.never,
        semanticFormatterCallback: format == null
            ? null
            : (v) => format(_snap(v)),
        onChanged: _update,
        onChangeEnd: _finish,
      ),
    );
  }
}
