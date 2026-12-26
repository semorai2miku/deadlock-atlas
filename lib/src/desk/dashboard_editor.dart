import 'dart:async';

import 'package:flutter/services.dart';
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

/// 直接在首页排布真实组件。原布局一直保留到保存事务成功。
class DashboardEditor extends StatefulWidget {
  const DashboardEditor({
    required this.initial,
    required this.preview,
    required this.onClose,
    super.key,
  });
  final Dashboard initial;
  final Widget Function(HomeBlock) preview;
  final VoidCallback onClose;

  @override
  State<DashboardEditor> createState() => _DashboardEditorState();
}

class _DashboardEditorState extends State<DashboardEditor> {
  final _scroll = ScrollController();
  // 工具栏的按钮可能在操作后消失，焦点留在编辑区才能继续使用快捷键。
  final _shortcuts = FocusScopeNode(debugLabel: 'dashboard-editor');
  late Dashboard _draft = widget.initial;
  bool _busy = false;
  final _previews = <HomeBlock, Widget>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _shortcuts.canRequestFocus) _shortcuts.requestFocus();
    });
  }

  void _apply(Iterable<HomeBlock> items, [Iterable<HomeBlock>? full]) {
    setState(() => _draft = Dashboard(items, full ?? _draft.wide));
  }

  void _add(HomeBlock block) {
    _apply([..._draft.blocks, block]);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final end = _scroll.position.maxScrollExtent;
      if (context.reduceMotion) {
        _scroll.jumpTo(end);
      } else {
        unawaited(
          _scroll.animateTo(
            end,
            duration: const Duration(milliseconds: 210),
            curve: Curves.easeOutCubic,
          ),
        );
      }
    });
  }

  void _nudge(HomeBlock block, int shift) {
    final list = _draft.blocks.toList();
    final from = list.indexOf(block);
    final to = from + shift;
    if (to < 0 || to >= list.length) return;
    list.insert(to, list.removeAt(from));
    _apply(list);
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await AtlasScope.read(context)
        .change((lib) => lib.arrange(_draft));
    if (!mounted) return;
    if (ok) {
      widget.onClose();
    } else {
      setState(() => _busy = false);
      notifyUser(context, '保存布局失败，已保留当前草稿');
    }
  }

  @override
  void dispose() {
    _shortcuts.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final blocks = _draft.blocks;
    final options = HomeBlock.values.where((block) => !blocks.contains(block));
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (!_busy) widget.onClose();
        },
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () =>
            unawaited(_save()),
      },
      child: FocusScope(
        node: _shortcuts,
        child: AbsorbPointer(
          absorbing: _busy,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 6,
                spacing: 12,
                children: [
                  Text('编辑首页', style: context.type.headlineSmall),
                  Wrap(
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      TextButton(
                        onPressed: () =>
                            setState(() => _draft = const Dashboard.defaults()),
                        child: const Text('恢复默认'),
                      ),
                      TextButton(
                        onPressed: widget.onClose,
                        child: const Text('取消'),
                      ),
                      const SizedBox(width: 6),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 42),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 9,
                          ),
                        ),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: Text(_busy ? '正在保存' : '保存布局'),
                        onPressed: _save,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: SingleChildScrollView(
                  controller: _scroll,
                  key: const Key('editor-scroll'),
                  padding: const EdgeInsets.only(right: 10, bottom: 30),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            options.isEmpty ? '全部组件已添加' : '添加组件',
                            style: context.type.labelLarge,
                          ),
                          for (final block in options)
                            ActionChip(
                              key: ValueKey('add-${block.name}'),
                              visualDensity: VisualDensity.compact,
                              avatar: const Icon(Icons.add_rounded, size: 17),
                              label: Text(block.label),
                              onPressed: () => _add(block),
                            ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 14),
                        child: Text(
                          '拖动卡片调整位置，松开后吸附到蓝色框内。',
                          style: context.type.bodySmall,
                        ),
                      ),
                      if (blocks.isEmpty)
                        const LumaStatus.empty(title: '选择上方组件开始排列')
                      else
                        LumaResponsive(
                          select: (width) => width >= 780,
                          builder: (wide) => LumaSnapGrid<HomeBlock>(
                            key: ValueKey(wide),
                            scroll: _scroll,
                            items: blocks,
                            rows: (order) => Dashboard(
                              order,
                              _draft.wide,
                            ).rows(twoColumns: wide),
                            extent:
                                scale.clamp(1.0, 1.4) *
                                (context.luma.gap < 16 ? 168.0 : 186.0),
                            onReorder: _apply,
                            builder: (block) => _EditorTile(
                              key: ValueKey('enabled-${block.name}'),
                              block: block,
                              wide: _draft.wide.contains(block),
                              up: blocks.first == block
                                  ? null
                                  : () => _nudge(block, -1),
                              down: blocks.last == block
                                  ? null
                                  : () => _nudge(block, 1),
                              remove: () =>
                                  _apply(blocks.where((b) => b != block)),
                              resize: () {
                                final wide = _draft.wide.toSet();
                                if (!wide.add(block)) wide.remove(block);
                                _apply(blocks, wide);
                              },
                              preview: _previews.putIfAbsent(
                                block,
                                () => widget.preview(block),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditorTile extends StatelessWidget {
  const _EditorTile({
    required this.block,
    required this.wide,
    required this.preview,
    required this.up,
    required this.down,
    required this.remove,
    required this.resize,
    super.key,
  });
  final HomeBlock block;
  final bool wide;
  final VoidCallback? up, down;
  final VoidCallback remove, resize;
  final Widget preview;

  @override
  Widget build(BuildContext context) {
    final label = block.label;
    Widget action(
      String tip,
      IconData icon,
      VoidCallback? onPressed, {
      bool active = false,
    }) => IconButton(
      tooltip: tip,
      icon: Icon(icon, size: 18),
      onPressed: onPressed,
      visualDensity: VisualDensity.compact,
      color: active ? context.colors.primary : context.colors.onSurfaceVariant,
    );
    return Material(
      color: context.luma.panel,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ColoredBox(
            color: context.luma.inset,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
              child: LumaResponsive(
                select: (w) => w >= 320,
                builder: (roomy) => Row(
                  children: [
                    Icon(
                      Icons.drag_indicator_rounded,
                      size: 19,
                      color: context.colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        label,
                        style: context.type.titleSmall,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                    if (roomy) ...[
                      action('上移$label', Icons.keyboard_arrow_up_rounded, up),
                      action(
                        '下移$label',
                        Icons.keyboard_arrow_down_rounded,
                        down,
                      ),
                    ],
                    action(
                      wide ? '$label改为并排' : '$label占满一行',
                      wide
                          ? Icons.crop_landscape_rounded
                          : Icons.view_column_outlined,
                      resize,
                      active: wide,
                    ),
                    action(
                      '移除$label',
                      Icons.remove_circle_outline_rounded,
                      remove,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ClipRect(
              child: IgnorePointer(
                child: ExcludeFocus(
                  child: ExcludeSemantics(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        OverflowBox(
                          alignment: Alignment.topCenter,
                          minHeight: 0,
                          maxHeight: double.infinity,
                          child: preview,
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: 23,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  context.luma.panel.withValues(alpha: 0),
                                  context.luma.panel,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
