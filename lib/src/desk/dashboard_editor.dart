import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/dashboard.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

extension BlockLabel on HomeBlock {
  String get label => switch (this) {
    HomeBlock.profile => '个人概览',
    HomeBlock.recent => '最近对局',
    HomeBlock.leaders => '英雄胜率',
    HomeBlock.saved => '收藏出装',
    HomeBlock.updates => '更新日志',
    HomeBlock.favoriteHeroes => '常用英雄',
    HomeBlock.quickSearch => '快捷搜索',
    HomeBlock.publicMatches => '公开对局',
  };
}

Future<void> editDashboard(BuildContext context) async {
  final desk = AtlasScope.read(context);
  final layout = await showDialog<Dashboard>(
    context: context,
    builder: (_) => _Editor(desk.library.dashboard),
  );
  if (layout == null) return;
  final saved = await desk.change((lib) => lib.arrange(layout));
  if (!saved && context.mounted) notifyUser(context, '首页布局保存失败，已保留原布局');
}

class _Editor extends StatefulWidget {
  const _Editor(this.saved);
  final Dashboard saved;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final _list = widget.saved.blocks.toList();
  late final _wide = widget.saved.wide.toSet();
  void _reset() {
    setState(() {
      const defaults = Dashboard.defaults();
      _list
        ..clear()
        ..addAll(defaults.blocks);
      _wide
        ..clear()
        ..addAll(defaults.wide);
    });
  }

  void _move(int original, int next) {
    setState(() {
      final item = _list.removeAt(original);
      _list.insert(next, item);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('编辑首页'),
      content: SizedBox(
        width: 515,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '拖动左侧手柄调整顺序。宽窗口默认并排显示两个组件，也可以让单个组件占满一行。',
                style: context.type.bodySmall,
              ),
              const SizedBox(height: 12),
              if (_list.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 18),
                  child: Text('从下面选择想要的组件'),
                ),
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: _list.length,
                onReorderItem: _move,
                itemBuilder: (context, index) {
                  final block = _list[index];
                  final full = _wide.contains(block);
                  return Material(
                    key: ValueKey('enabled-${block.name}'),
                    color: Colors.transparent,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          ReorderableDragStartListener(
                            index: index,
                            child: MouseRegion(
                              cursor: SystemMouseCursors.grab,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 12,
                                ),
                                child: Icon(
                                  Icons.drag_indicator_rounded,
                                  color: context.colors.outline,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              block.label,
                              style: context.type.titleSmall,
                            ),
                          ),
                          if (MediaQuery.sizeOf(context).width > 515) ...[
                            IconButton(
                              tooltip: '上移${block.label}',
                              onPressed: index == 0
                                  ? null
                                  : () => _move(index, index - 1),
                              icon: const Icon(Icons.keyboard_arrow_up_rounded),
                            ),
                            IconButton(
                              tooltip: '下移${block.label}',
                              onPressed: index == _list.length - 1
                                  ? null
                                  : () => _move(index, index + 1),
                              icon: const Icon(
                                Icons.keyboard_arrow_down_rounded,
                              ),
                            ),
                          ],
                          IconButton(
                            tooltip: full
                                ? '${block.label}改为并排'
                                : '${block.label}占满一行',
                            icon: Icon(
                              full
                                  ? Icons.crop_landscape_rounded
                                  : Icons.view_column_outlined,
                              color: full ? context.colors.primary : null,
                            ),
                            onPressed: () => setState(() {
                              if (full) {
                                _wide.remove(block);
                              } else {
                                _wide.add(block);
                              }
                            }),
                          ),
                          IconButton(
                            tooltip: '移除${block.label}',
                            onPressed: () => setState(() {
                              _list.removeAt(index);
                              _wide.remove(block);
                            }),
                            icon: const Icon(
                              Icons.remove_circle_outline_rounded,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              const Divider(),
              const SizedBox(height: 16),
              Text('可添加的组件', style: context.type.titleSmall),
              const SizedBox(height: 9),
              if (_list.length == HomeBlock.values.length)
                const Text('已添加全部组件')
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final block in HomeBlock.values)
                      if (!_list.contains(block))
                        ActionChip(
                          key: ValueKey('add-${block.name}'),
                          avatar: const Icon(Icons.add_rounded, size: 18),
                          label: Text(block.label),
                          onPressed: () => setState(() => _list.add(block)),
                        ),
                  ],
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _reset, child: const Text('恢复默认')),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, Dashboard(_list, _wide)),
          child: const Text('保存布局'),
        ),
      ],
    );
  }
}
