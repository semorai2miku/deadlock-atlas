import 'package:luma/src/l10n/strings.dart';
import 'package:luma/src/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

/// 仅在确认后交付不透明颜色。预览和调节不触发宿主的主题重建或保存。
Future<Color?> pickLumaColor(BuildContext context, Color initial) =>
    showDialog<Color>(context: context, builder: (_) => _ColorDialog(initial));

class _ColorDialog extends StatefulWidget {
  const _ColorDialog(this.color);
  final Color color;

  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  late HSVColor _hsv = HSVColor.fromColor(widget.color);
  late final _hex = TextEditingController(text: _code);
  bool _valid = true;

  String get _code => _hsv
      .toColor()
      .toARGB32()
      .toRadixString(16)
      .padLeft(8, '0')
      .substring(2)
      .toUpperCase();

  void _type(String text) {
    final code = text.trim().replaceFirst(RegExp(r'^#'), '');
    setState(() {
      _valid = RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(code);
      if (_valid) {
        _hsv = HSVColor.fromColor(
          Color(0xFF000000 | int.parse(code, radix: 16)),
        );
      }
    });
  }

  void _adjust(HSVColor value) {
    setState(() {
      _hsv = value;
      _valid = true;
      _hex.text = _code;
    });
  }

  void _confirm() {
    if (_valid) Navigator.of(context).pop(_hsv.toColor());
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = _hsv.toColor();
    Widget slider(
      String title,
      double value,
      HSVColor Function(double) update, {
      double max = 1,
    }) {
      final label = max == 1
          ? '${(value * 100).round()}%'
          : '${value.round()}°';
      return Column(
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: context.type.labelLarge)),
              Text(label, style: context.type.bodySmall),
            ],
          ),
          Slider(
            key: ValueKey('color-$title'),
            value: value,
            max: max,
            label: label,
            onChanged: (v) => _adjust(update(v)),
          ),
        ],
      );
    }

    return AlertDialog(
      scrollable: true,
      title: Text(context.l10n.customColor),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: context.colors.outlineVariant),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: TextField(
                    key: const Key('color-hex'),
                    controller: _hex,
                    textCapitalization: TextCapitalization.characters,
                    onChanged: _type,
                    onSubmitted: (_) => _confirm(),
                    decoration: InputDecoration(
                      labelText: context.l10n.colorValue,
                      prefixText: '# ',
                      hintText: '1684EF',
                      errorText: _valid ? null : context.l10n.invalidColor,
                      errorMaxLines: 2,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: context.luma.gap),
            slider(context.l10n.hue, _hsv.hue, _hsv.withHue, max: 360),
            slider(
              context.l10n.saturation,
              _hsv.saturation,
              _hsv.withSaturation,
            ),
            slider(context.l10n.brightness, _hsv.value, _hsv.withValue),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: _valid ? _confirm : null,
          child: Text(context.l10n.apply),
        ),
      ],
    );
  }
}
