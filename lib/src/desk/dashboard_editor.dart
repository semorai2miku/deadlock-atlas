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

/// 一棵卡片树和一个滚动位置。草稿只改变布局和操作层，保存成功后才替换本机配置。
class DashboardEditor extends StatefulWidget {
  const DashboardEditor({required this.tile, super.key});
  final Widget Function(HomeBlock, bool editing) tile;

  @override
  State<DashboardEditor> createState() => _DashboardEditorState();
}

class _DashboardEditorState extends State<DashboardEditor> {
  final _scroll = ScrollController();
  final _shortcuts = FocusScopeNode(debugLabel: 'dashboard-editor');
  final _highlight = ValueNotifier<HomeBlock?>(null);
  final _tiles = <(HomeBlock, bool), Widget>{};
  Dashboard? _draft;
  bool _busy = false;

  void _edit() {
    Tooltip.dismissAllToolTips();
    final saved = AtlasScope.read(context).library.dashboard;
    _highlight.value = saved.blocks.firstOrNull;
    setState(() => _draft = saved);
    _shortcuts.requestFocus();
  }

  void _cancel() {
    if (_busy) return;
    Tooltip.dismissAllToolTips();
    setState(() => _draft = null);
  }

  void _apply(Iterable<HomeBlock> items, [Iterable<HomeBlock>? full]) {
    if (_draft == null || _busy) return;
    setState(() => _draft = Dashboard(items, full ?? _draft!.wide));
  }

  void _add(HomeBlock block) {
    _highlight.value = block;
    _apply([..._draft!.blocks, block]);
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
    final list = _draft!.blocks.toList();
    final from = list.indexOf(block);
    final to = from + shift;
    if (to < 0 || to >= list.length) return;
    list.insert(to, list.removeAt(from));
    _apply(list);
  }

  Future<void> _save() async {
    final draft = _draft;
    if (_busy || draft == null) return;
    Tooltip.dismissAllToolTips();
    setState(() => _busy = true);
    final ok = await AtlasScope.read(context)
        .change((lib) => lib.arrange(draft));
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _draft = null;
    });
    if (!ok) notifyUser(context, '保存布局失败，已保留当前草稿');
  }

  @override
  void dispose() {
    _shortcuts.dispose();
    _scroll.dispose();
    _highlight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final layout = _draft ?? desk.library.dashboard;
    final editing = _draft != null;
    final blocks = layout.blocks;
    final options = HomeBlock.values.where((block) => !blocks.contains(block));
    return CallbackShortcuts(
      bindings: {
        if (editing) ...{
          const SingleActivator(LogicalKeyboardKey.escape): _cancel,
          const SingleActivator(LogicalKeyboardKey.keyS, control: true): _save,
        },
      },
      child: FocusScope(
        node: _shortcuts,
        child: AbsorbPointer(
          absorbing: _busy,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHead(
                '首页',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 5,
                  children: [
                    if (!editing)
                      IconButton(
                        tooltip: '快速搜索  Ctrl K',
                        onPressed: desk.openSearch,
                        icon: const Icon(Icons.search_rounded),
                      )
                    else ...[
                      IconButton(
                        tooltip: '恢复默认',
                        onPressed: () {
                          _highlight.value = HomeBlock.profile;
                          setState(() => _draft = const Dashboard.defaults());
                        },
                        icon: const Icon(Icons.restart_alt_rounded),
                      ),
                      if (options.isNotEmpty)
                        PopupMenuButton<HomeBlock>(
                          key: const Key('add-home'),
                          tooltip: '添加组件',
                          icon: const Icon(Icons.add_rounded),
                          position: PopupMenuPosition.under,
                          onSelected: _add,
                          itemBuilder: (_) => [
                            for (final block in options)
                              PopupMenuItem(
                                key: ValueKey('add-${block.name}'),
                                value: block,
                                child: Text(block.label),
                              ),
                          ],
                        ),
                      IconButton(
                        tooltip: '取消编辑',
                        onPressed: _cancel,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                    IconButton.filledTonal(
                      key: Key(editing ? 'save-home' : 'edit-home'),
                      tooltip: editing ? '保存布局' : '编辑首页',
                      onPressed: editing ? _save : _edit,
                      style: editing
                          ? IconButton.styleFrom(
                              backgroundColor: const Color(0xff4dd994),
                              foregroundColor: const Color(0xff062b1b),
                            )
                          : null,
                      icon: Icon(
                        editing ? Icons.check_rounded : Icons.edit_rounded,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ScrollConfiguration(
                  behavior: editing
                      ? ScrollConfiguration.of(context)
                            .copyWith(dragDevices: const {})
                      : ScrollConfiguration.of(context),
                  child: SingleChildScrollView(
                    controller: _scroll,
                    key: const Key('dashboard-scroll'),
                    primary: false,
                    child: Column(
                      children: [
                        if (blocks.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 40),
                            child: editing
                                ? const Text('点击右上角的 + 添加组件')
                                : FilledButton.icon(
                                    onPressed: _edit,
                                    icon: const Icon(Icons.add_rounded),
                                    label: const Text('添加首页组件'),
                                  ),
                          ),
                        LumaResponsive(
                          select: (width) => width >= 790,
                          builder: (wide) => LumaSnapGrid<HomeBlock>(
                            scroll: _scroll,
                            items: blocks,
                            gap: context.luma.gap,
                            editable: editing,
                            rows: (order) => Dashboard(
                              order,
                              layout.wide,
                            ).rows(twoColumns: wide),
                            onReorder: _apply,
                            builder: (block) => _EditorTile(
                              key: ValueKey('enabled-${block.name}'),
                              block: block,
                              editing: editing,
                              highlight: _highlight,
                              wide: layout.wide.contains(block),
                              up: blocks.first == block
                                  ? null
                                  : () => _nudge(block, -1),
                              down: blocks.last == block
                                  ? null
                                  : () => _nudge(block, 1),
                              remove: () =>
                                  _apply(blocks.where((b) => b != block)),
                              resize: () {
                                final full = layout.wide.toSet();
                                if (!full.add(block)) full.remove(block);
                                _apply(blocks, full);
                              },
                              child: _tiles.putIfAbsent((
                                block,
                                editing,
                              ), () => widget.tile(block, editing)),
                            ),
                          ),
                        ),
                      ],
                    ),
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
    required this.editing,
    required this.highlight,
    required this.wide,
    required this.up,
    required this.down,
    required this.remove,
    required this.resize,
    required this.child,
    super.key,
  });
  final HomeBlock block;
  final bool editing;
  final ValueNotifier<HomeBlock?> highlight;
  final bool wide;
  final VoidCallback? up;
  final VoidCallback? down;
  final VoidCallback remove;
  final VoidCallback resize;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = context.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 150);
    final color = context.colors;
    Widget action(String label, IconData icon, VoidCallback? run) =>
        IconButton.filledTonal(
          tooltip: label,
          onPressed: run,
          style: IconButton.styleFrom(
            backgroundColor: color.surfaceContainerHighest,
            foregroundColor: color.onSurface,
            elevation: 1,
            padding: EdgeInsets.zero,
            minimumSize: const Size.square(29),
            maximumSize: const Size.square(29),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: Icon(icon, size: 17),
        );

    return MouseRegion(
      onEnter: editing ? (_) => highlight.value = block : null,
      child: Listener(
        onPointerDown: editing ? (_) => highlight.value = block : null,
        child: ValueListenableBuilder(
          valueListenable: highlight,
          child: IgnorePointer(
            ignoring: editing,
            child: ExcludeFocus(
              excluding: editing,
              child: ExcludeSemantics(
                excluding: editing,
                child: RepaintBoundary(child: child),
              ),
            ),
          ),
          builder: (context, selected, content) {
            final dim = editing && selected != block;
            return Stack(
              children: [
                AnimatedOpacity(
                  duration: duration,
                  curve: Curves.easeOut,
                  opacity: dim ? .54 : 1,
                  child: content,
                ),
                if (editing)
                  Positioned(
                    top: 8,
                    right: 10,
                    child: Row(
                      spacing: 5,
                      children: [
                        if (!dim) ...[
                          action(
                            '上移${block.label}',
                            Icons.keyboard_arrow_up_rounded,
                            up,
                          ),
                          action(
                            '下移${block.label}',
                            Icons.keyboard_arrow_down_rounded,
                            down,
                          ),
                        ],
                        action(
                          wide ? '改为并排' : '占满一行',
                          wide
                              ? Icons.unfold_less_rounded
                              : Icons.swap_horiz_rounded,
                          resize,
                        ),
                        action(
                          '移除${block.label}',
                          Icons.remove_rounded,
                          remove,
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
