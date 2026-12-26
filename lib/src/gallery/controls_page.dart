import 'package:luma/luma_ui.dart';
import 'package:luma/src/gallery/samples.dart';
import 'package:material_ui/material_ui.dart';

class ControlsPage extends StatefulWidget {
  const ControlsPage({super.key});

  @override
  State<ControlsPage> createState() => _ControlsPageState();
}

class _ControlsPageState extends State<ControlsPage> {
  final _text = TextEditingController();
  final _selected = <String>{'图标', '标题'};
  String _alignment = '居中';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _toggle(String item, bool selected) => setState(() {
    if (selected) {
      _selected.add(item);
    } else {
      _selected.remove(item);
    }
  });

  @override
  Widget build(BuildContext context) {
    final gap = SizedBox(height: context.luma.gap);
    return LumaColumns(
      first: Column(
        children: [
          LumaPanel(
            title: '文本输入',
            child: TextField(
              key: const ValueKey('preview-input'),
              controller: _text,
              maxLength: 32,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: '输入预览文字',
                prefixIcon: const Icon(Icons.short_text_rounded),
                suffixIcon: _text.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: '清空输入',
                        onPressed: () => setState(_text.clear),
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
          ),
          gap,
          LumaPanel(
            title: '选择可见元素',
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final value in ['图标', '标题', '说明'])
                  FilterChip(
                    label: Text(value),
                    selected: _selected.contains(value),
                    onSelected: (enabled) => _toggle(value, enabled),
                  ),
              ],
            ),
          ),
          gap,
          const ActionSamples(),
        ],
      ),
      second: Column(
        children: [
          LumaPanel(
            title: '实时预览',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: context.luma.inset,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  constraints: const BoxConstraints(minHeight: 165),
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: switch (_alignment) {
                      '左对齐' => CrossAxisAlignment.start,
                      '右对齐' => CrossAxisAlignment.end,
                      _ => CrossAxisAlignment.center,
                    },
                    spacing: 8,
                    children: [
                      if (_selected.contains('图标'))
                        Icon(
                          Icons.layers_outlined,
                          color: context.colors.primary,
                          size: 36,
                        ),
                      if (_selected.contains('标题'))
                        Text(
                          _text.text.isEmpty ? 'Luma UI' : _text.text,
                          style: context.type.titleMedium,
                        ),
                      if (_selected.contains('说明'))
                        Text('文字和选项会在这里同步显示', style: context.type.bodySmall),
                      if (_selected.isEmpty)
                        Text('没有可见元素', style: context.type.bodySmall),
                    ],
                  ),
                ),
                gap,
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final value in ['左对齐', '居中', '右对齐'])
                      ChoiceChip(
                        label: Text(value),
                        showCheckmark: false,
                        selected: _alignment == value,
                        onSelected: (_) => setState(() => _alignment = value),
                      ),
                  ],
                ),
              ],
            ),
          ),
          gap,
          const SliderSample(),
        ],
      ),
    );
  }
}

class SliderSample extends StatefulWidget {
  const SliderSample({super.key, this.showProgress = false});
  final bool showProgress;

  @override
  State<SliderSample> createState() => _SliderSampleState();
}

class _SliderSampleState extends State<SliderSample> {
  double _value = .64;

  @override
  Widget build(BuildContext context) {
    final label = '${(_value * 100).round()}%';
    return LumaPanel(
      title: widget.showProgress ? '进度指示' : '滑动选择',
      trailing: Text(
        label,
        style: context.type.titleSmall?.copyWith(
          color: context.colors.primary,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      child: Column(
        children: [
          if (widget.showProgress) ...[
            SizedBox.square(
              dimension: 76,
              child: CircularProgressIndicator(
                value: _value,
                strokeWidth: 8,
                strokeCap: StrokeCap.round,
                backgroundColor: context.luma.inset,
              ),
            ),
            const SizedBox(height: 24),
            LinearProgressIndicator(
              value: _value,
              minHeight: 9,
              borderRadius: BorderRadius.circular(6),
            ),
            const SizedBox(height: 14),
          ],
          Slider(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 18),
            value: _value,
            semanticFormatterCallback: (value) => '${(value * 100).round()}%',
            onChanged: (value) => setState(() => _value = value),
          ),
        ],
      ),
    );
  }
}
