import 'package:luma/src/l10n/strings.dart';
import 'package:luma/src/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

/// 紧凑图标选择器，每个选项都保留可聚焦的独立点击区域。
class LumaIconChoice<T extends Object> extends StatelessWidget {
  const LumaIconChoice({
    required this.value,
    required this.options,
    required this.onChanged,
    super.key,
  });

  final T value;
  final Map<T, ({IconData icon, String label})> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Material(
    borderRadius: BorderRadius.circular(18),
    color: context.luma.panel,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final option in options.entries)
          IconButton(
            tooltip: option.value.label,
            isSelected: value == option.key,
            icon: Icon(option.value.icon, size: 20),
            style: IconButton.styleFrom(
              backgroundColor: value == option.key
                  ? context.luma.selection
                  : null,
              foregroundColor: value == option.key
                  ? context.colors.primary
                  : context.colors.onSurfaceVariant,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: () => onChanged(option.key),
          ),
      ],
    ),
  );
}

/// 选中色样同时使用轮廓、对勾和语义状态，不只依赖色差。
class LumaSwatches<T extends Object> extends StatelessWidget {
  const LumaSwatches({
    required this.value,
    required this.options,
    required this.onChanged,
    super.key,
  });
  final T value;
  final Map<T, ({Color color, String label})> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 1,
    runSpacing: 4,
    children: [
      for (final entry in options.entries)
        _swatch(context, entry.key, entry.value),
    ],
  );

  Widget _swatch(
    BuildContext context,
    T item,
    ({Color color, String label}) data,
  ) {
    final selected = item == value;
    final dark =
        ThemeData.estimateBrightnessForColor(data.color) == Brightness.dark;
    return Semantics(
      selected: selected,
      child: IconButton(
        key: ValueKey(item),
        onPressed: () => onChanged(item),
        tooltip: data.label,
        padding: const EdgeInsets.all(5),
        iconSize: 38,
        icon: AnimatedContainer(
          duration: context.reduceMotion ? Duration.zero : LumaTheme.transition,
          width: 38,
          height: 38,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? context.colors.primary : Colors.transparent,
              width: 2,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: data.color,
              shape: BoxShape.circle,
            ),
            child: selected
                ? Icon(
                    Icons.check_rounded,
                    color: dark ? Colors.white : Colors.black,
                    size: 18,
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

/// 适用于可提交操作，执行期间防止重复提交。错误交给宿主处理。
class LumaTaskButton extends StatefulWidget {
  const LumaTaskButton({
    required this.label,
    required this.task,
    required this.onError,
    this.icon,
    this.busyLabel,
    super.key,
  });

  final String label;
  final String? busyLabel;
  final IconData? icon;
  final Future<void> Function()? task;
  final void Function(Object error, StackTrace stackTrace) onError;

  @override
  State<LumaTaskButton> createState() => _LumaTaskButtonState();
}

class _LumaTaskButtonState extends State<LumaTaskButton> {
  bool _running = false;

  Future<void> _submit() async {
    final task = widget.task;
    if (_running || task == null) return;
    setState(() => _running = true);
    try {
      await task();
    } catch (error, stackTrace) {
      if (mounted) widget.onError(error, stackTrace);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: _running || widget.task == null ? null : _submit,
    icon: _running
        ? SizedBox.square(
            dimension: 17,
            child: CircularProgressIndicator(
              value: context.reduceMotion ? 0.6 : null,
              strokeWidth: 2,
            ),
          )
        : widget.icon == null
        ? null
        : Icon(widget.icon, size: 19),
    label: Text(
      _running ? widget.busyLabel ?? context.l10n.working : widget.label,
    ),
  );
}
