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
                                  ? Wrap(
                                      alignment: WrapAlignment.center,
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        for (final block in options)
                                          ActionChip(
                                            key: ValueKey('add-${block.name}'),
                                            avatar: const Icon(
                                              Icons.add_rounded,
                                              size: 16,
                                            ),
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
