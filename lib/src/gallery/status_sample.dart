import 'dart:async';

import 'package:luma/luma_ui.dart';
import 'package:material_ui/material_ui.dart';

enum _Preview {
  loading('加载中'),
  empty('空内容'),
  failure('失败');

  const _Preview(this.label);
  final String label;
}

class StatusSample extends StatefulWidget {
  const StatusSample({super.key});

  @override
  State<StatusSample> createState() => _StatusSampleState();
}

class _StatusSampleState extends State<StatusSample> {
  _Preview _preview = _Preview.empty;
  Timer? _retry;

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }

  void _select(_Preview value) {
    _retry?.cancel();
    setState(() => _preview = value);
  }

  void _simulateRetry() {
    _select(_Preview.loading);
    _retry = Timer(
      const Duration(milliseconds: 850),
      () => _select(_Preview.empty),
    );
  }

  @override
  Widget build(BuildContext context) => LumaPanel(
    title: '内容状态',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final item in _Preview.values)
              ChoiceChip(
                label: Text(item.label),
                selected: item == _preview,
                showCheckmark: false,
                onSelected: (_) => _select(item),
              ),
          ],
        ),
        SizedBox(height: context.luma.gap),
        DecoratedBox(
          decoration: BoxDecoration(
            color: context.luma.inset,
            borderRadius: BorderRadius.circular(16),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 236),
            child: Center(
              child: switch (_preview) {
                _Preview.loading => const LumaStatus.loading(),
                _Preview.empty => const LumaStatus.empty(),
                _Preview.failure => LumaStatus.failure(retry: _simulateRetry),
              },
            ),
          ),
        ),
      ],
    ),
  );
}
