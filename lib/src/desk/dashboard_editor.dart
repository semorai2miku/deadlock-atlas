import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, listEquals, setEquals;
import 'package:flutter/services.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/dashboard.dart';
import 'package:luma/src/desk/exit_safety.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

extension BlockLabel on HomeBlock {
  String label(BuildContext context) => switch (this) {
    HomeBlock.profile => context.l10n.profileOverview,
    HomeBlock.recent => context.l10n.recentMatches,
    HomeBlock.leaders => context.l10n.heroWinRates,
    HomeBlock.saved => context.l10n.savedBuilds,
    HomeBlock.updates => context.l10n.patchNotes,
    HomeBlock.favoriteHeroes => context.l10n.mostPlayed,
    HomeBlock.quickSearch => context.l10n.quickSearch,
    HomeBlock.publicMatches => context.l10n.publicMatches,
  };
}

/// 一棵卡片树和一个滚动位置。草稿只改变布局和操作层，保存成功后才替换本机配置。
class DashboardEditor extends StatefulWidget {
  const DashboardEditor({required this.tile, super.key});
  final Widget Function(HomeBlock, bool editing) tile;

  static const _buttonSize = 40.0;
  static const _end = 10.0;
  static const _gap = 5.0;

  /// 只在手机编辑时为手柄和移除按钮让出标题末端，正文仍用完整宽度。
  static double titleInset(BuildContext context, bool editing) {
    if (!editing || defaultTargetPlatform != TargetPlatform.android) return 0;
    return _end + 2 * (_buttonSize + _gap) - context.luma.padding;
  }

  @override
  State<DashboardEditor> createState() => _DashboardEditorState();
}

class _DashboardEditorState extends State<DashboardEditor>
    with ExitGuard<DashboardEditor> {
  @override
  ExitSafety get exitSafety {
    if (_busy) return ExitSafety.busy;
    final draft = _draft;
    if (draft == null) return ExitSafety.ready;
    final saved = AtlasScope.read(context).library.dashboard;
    return listEquals(draft.blocks, saved.blocks) &&
            setEquals(draft.wide, saved.wide)
        ? ExitSafety.ready
        : ExitSafety.unsaved;
  }

  final _scroll = ScrollController();
  final _shortcuts = FocusScopeNode(debugLabel: 'dashboard-editor');
  final _highlight = ValueNotifier<HomeBlock?>(null);
  final _tiles = <(HomeBlock, bool), Widget>{};
  Dashboard? _draft;
  bool _busy = false;
  Dashboard? _followDraft;
  double? _lastTarget;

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
    _followDraft = _draft;
    _lastTarget = null;
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealAddedCard());
  }

  // 异步内容可能晚于首帧撑高卡片。只跟随这次新增，用户接管滚动后不再追到底部。
  void _revealAddedCard() {
    if (!mounted ||
        _followDraft == null ||
        _followDraft != _draft ||
        !_scroll.hasClients) {
      return;
    }
    final end = _scroll.position.maxScrollExtent;
    if (end == _lastTarget || _scroll.position.extentAfter == 0) return;
    _lastTarget = end;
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
    if (!ok) notifyUser(context, context.l10n.layoutNotSaved);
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
    final activeEditor = editing && TickerMode.valuesOf(context).enabled;
    return PopScope<void>(
      canPop: !activeEditor,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && activeEditor && !_busy && desk.section == Section.home) {
          _cancel();
        }
      },
      child: CallbackShortcuts(
        bindings: {
          if (editing) ...{
            const SingleActivator(LogicalKeyboardKey.escape): _cancel,
            const SingleActivator(LogicalKeyboardKey.keyS, control: true):
                _save,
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
                  context.l10n.home,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 5,
                    children: [
                      if (!editing)
                        IconButton(
                          tooltip:
                              defaultTargetPlatform == TargetPlatform.android
                              ? context.l10n.quickSearch
                              : context.l10n.searchShortcut,
                          onPressed: desk.openSearch,
                          icon: const Icon(Icons.search_rounded),
                        )
                      else ...[
                        IconButton(
                          tooltip: context.l10n.restoreDefault,
                          onPressed: () {
                            _highlight.value = HomeBlock.profile;
                            setState(() => _draft = const Dashboard.defaults());
                          },
                          icon: const Icon(Icons.restart_alt_rounded),
                        ),
                        if (blocks.isNotEmpty && options.isNotEmpty)
                          PopupMenuButton<HomeBlock>(
                            key: const Key('add-home'),
                            tooltip: context.l10n.addWidget,
                            icon: const Icon(Icons.add_rounded),
                            position: PopupMenuPosition.under,
                            onSelected: _add,
                            itemBuilder: (_) => [
                              for (final block in options)
                                PopupMenuItem(
                                  key: ValueKey('add-${block.name}'),
                                  value: block,
                                  child: Text(block.label(context)),
                                ),
                            ],
                          ),
                        IconButton(
                          tooltip: context.l10n.cancelEditing,
                          onPressed: _cancel,
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                      IconButton.filledTonal(
                        key: Key(editing ? 'save-home' : 'edit-home'),
                        tooltip: editing
                            ? context.l10n.saveLayout
                            : context.l10n.editHome,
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
                  child: Listener(
                    onPointerDown: (_) => _followDraft = null,
                    onPointerSignal: (_) => _followDraft = null,
                    child: NotificationListener<ScrollMetricsNotification>(
                      onNotification: (event) {
                        if (event.depth == 0) _revealAddedCard();
                        return false;
                      },
                      child: _cards(layout, editing, options),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _cards(Dashboard layout, bool editing, Iterable<HomeBlock> options) {
    final blocks = layout.blocks;
    final gap = context.luma.gap;
    final padding = EdgeInsets.only(
      bottom: gap + MediaQuery.paddingOf(context).bottom,
    );
    const scrollKey = Key('dashboard-scroll');
    if (blocks.isEmpty) {
      return SingleChildScrollView(
        key: scrollKey,
        controller: _scroll,
        padding: padding,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: editing
              ? Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final block in options)
                      ActionChip(
                        key: ValueKey('add-${block.name}'),
                        avatar: const Icon(Icons.add_rounded, size: 16),
                        label: Text(block.label(context)),
                        onPressed: () => _add(block),
                      ),
                  ],
                )
              : FilledButton.icon(
                  onPressed: _edit,
                  icon: const Icon(Icons.add_rounded),
                  label: Text(context.l10n.addHomeWidget),
                ),
        ),
      );
    }

    Widget tile(HomeBlock block, {int? handle}) => _EditorTile(
      key: ValueKey('enabled-${block.name}'),
      block: block,
      handle: handle,
      editing: editing,
      highlight: _highlight,
      wide: layout.wide.contains(block),
      up: blocks.first == block ? null : () => _nudge(block, -1),
      down: blocks.last == block ? null : () => _nudge(block, 1),
      remove: () => _apply(blocks.where((b) => b != block)),
      resize: () {
        final full = layout.wide.toSet();
        if (!full.add(block)) full.remove(block);
        _apply(blocks, full);
      },
      child: _tiles.putIfAbsent((
        block,
        editing,
      ), () => widget.tile(block, editing)),
    );

    // 触摸屏只有手柄发起排序。浏览、编辑和保存始终复用同一条列表。
    if (defaultTargetPlatform == TargetPlatform.android) {
      return ReorderableList(
        key: scrollKey,
        primary: false,
        controller: _scroll,
        padding: padding,
        // 首页最多八张不同高度的卡片。保留已测量的卡片，避免换位或
        // 新增卡片时根据一小部分可见卡片反复估算列表终点。
        scrollCacheExtent: ScrollCacheExtent.viewport(blocks.length.toDouble()),
        itemCount: blocks.length,
        itemBuilder: (_, index) => Padding(
          key: ValueKey(blocks[index]),
          padding: EdgeInsets.only(bottom: gap),
          child: tile(blocks[index], handle: index),
        ),
        onReorderItem: (from, to) {
          if (from == to || !editing) return;
          final next = blocks.toList();
          next.insert(to, next.removeAt(from));
          _apply(next);
        },
        proxyDecorator: (child, _, animation) => Material(
          type: MaterialType.transparency,
          child: ScaleTransition(
            scale: animation.drive(
              Tween(begin: 1.0, end: context.reduceMotion ? 1.0 : .97),
            ),
            child: child,
          ),
        ),
      );
    }
    return ScrollConfiguration(
      behavior: editing
          ? ScrollConfiguration.of(context).copyWith(dragDevices: const {})
          : ScrollConfiguration.of(context),
      child: SingleChildScrollView(
        controller: _scroll,
        key: scrollKey,
        primary: false,
        padding: padding,
        child: LumaResponsive(
          select: (width) => width >= 790,
          builder: (wide) => LumaSnapGrid<HomeBlock>(
            scroll: _scroll,
            items: blocks,
            gap: gap,
            editable: editing,
            rows: (order) =>
                Dashboard(order, layout.wide).rows(twoColumns: wide),
            onReorder: _apply,
            builder: tile,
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
    required this.handle,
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
  final int? handle;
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
    final mobile = handle != null;
    final actionSize = mobile ? DashboardEditor._buttonSize : 29.0;
    Widget action(String label, IconData icon, VoidCallback? run) =>
        IconButton.filledTonal(
          tooltip: label,
          onPressed: run,
          style: IconButton.styleFrom(
            backgroundColor: color.surfaceContainerHighest,
            foregroundColor: color.onSurface,
            elevation: 1,
            padding: EdgeInsets.zero,
            minimumSize: Size.square(actionSize),
            maximumSize: Size.square(actionSize),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: Icon(icon, size: 17),
        );

    return MouseRegion(
      onEnter: editing && !mobile ? (_) => highlight.value = block : null,
      child: Listener(
        onPointerDown: editing && !mobile
            ? (_) => highlight.value = block
            : null,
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
            final dim = editing && !mobile && selected != block;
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
                    right: DashboardEditor._end,
                    child: Row(
                      spacing: DashboardEditor._gap,
                      children: [
                        if (!mobile && !dim) ...[
                          action(
                            context.l10n.moveUp(block.label(context)),
                            Icons.keyboard_arrow_up_rounded,
                            up,
                          ),
                          action(
                            context.l10n.moveDown(block.label(context)),
                            Icons.keyboard_arrow_down_rounded,
                            down,
                          ),
                        ],
                        if (handle case final index?)
                          ReorderableDragStartListener(
                            key: ValueKey('drag-${block.name}'),
                            index: index,
                            child: Semantics(
                              label: context.l10n.dragWidget(
                                block.label(context),
                              ),
                              onDecrease: up,
                              onIncrease: down,
                              child: CircleAvatar(
                                radius: actionSize / 2,
                                backgroundColor: color.surfaceContainerHighest,
                                foregroundColor: color.onSurface,
                                child: const Icon(
                                  Icons.drag_indicator_rounded,
                                  size: 22,
                                ),
                              ),
                            ),
                          )
                        else
                          action(
                            wide
                                ? context.l10n.halfWidth
                                : context.l10n.fullWidth,
                            wide
                                ? Icons.unfold_less_rounded
                                : Icons.swap_horiz_rounded,
                            resize,
                          ),
                        action(
                          context.l10n.removeWidget(block.label(context)),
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
