import 'dart:async';

import 'package:flutter/services.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/navigation.dart';
import 'package:luma/src/desk/sidebar.dart';
import 'package:luma/src/desk/state.dart' show AtlasScope, AtlasState;
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class NavigationSetting extends StatelessWidget {
  const NavigationSetting({super.key});

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    return LumaTile(
      key: const Key('edit-bottom-navigation'),
      icon: Icons.view_carousel_outlined,
      title: context.l10n.bottomNavigation,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final page in desk.library.bottomLayout.shortcuts)
            Padding(
              padding: const EdgeInsets.only(right: 5),
              child: Icon(
                page.icon,
                size: 17,
                color: context.colors.onSurfaceVariant,
              ),
            ),
          const Icon(Icons.chevron_right_rounded, size: 20),
        ],
      ),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        constraints: const BoxConstraints(maxWidth: 560),
        builder: (_) => _Editor(desk),
      ),
    );
  }
}

class _Editor extends StatefulWidget {
  const _Editor(this.desk);
  final AtlasState desk;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late BottomLayout _layout = widget.desk.library.bottomLayout;
  int _selected = 0;
  int _revision = 0;

  Future<void> _save(BottomLayout next, int selected) async {
    if (_layout == next) return;
    final revision = ++_revision;
    setState(() {
      _layout = next;
      _selected = selected.clamp(0, next.shortcuts.length - 1);
    });
    final saved = await widget.desk.change(
      (library) => library.setBottomLayout(next),
    );
    if (!mounted || saved || revision != _revision) return;
    setState(() {
      _layout = widget.desk.library.bottomLayout;
      _selected = 0;
    });
    notifyUser(context, context.l10n.settingsNotSaved);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final colors = context.colors;
    final choices = _layout.others;
    final selected = _layout.shortcuts[_selected];
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    t.bottomNavigation,
                    style: context.type.titleLarge,
                  ),
                ),
                IconButton(
                  key: const Key('nav-defaults'),
                  tooltip: t.restoreDefault,
                  onPressed: () => _save(const BottomLayout.defaults(), 0),
                  icon: const Icon(Icons.restart_alt_rounded),
                ),
                IconButton.filled(
                  tooltip: t.close,
                  key: const Key('nav-done'),
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.check_rounded),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(t.navShortcuts, style: context.type.titleSmall),
                ),
                Text(
                  '${_layout.shortcuts.length + 2} / 5',
                  style: context.type.labelLarge?.copyWith(
                    color: colors.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _Slots(
              layout: _layout,
              selected: _selected,
              select: (index) => setState(() => _selected = index),
              place: (page, index) => _save(_layout.place(page, index), index),
              remove: (page) => _save(_layout.remove(page), _selected),
            ),
            const SizedBox(height: 20),
            Text(t.navChoices, style: context.type.titleSmall),
            const SizedBox(height: 5),
            Text(
              _layout.canAdd ? t.navAdd : t.navReplace(selected.label(t)),
              style: context.type.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, box) {
                final columns = box.maxWidth >= 416 ? 4 : 3;
                final width = (box.maxWidth - (columns - 1) * 8) / columns;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in choices)
                      SizedBox(
                        width: width,
                        height: 78,
                        child: _DraggablePage(
                          key: ValueKey('nav-choice-${item.name}'),
                          item: item,
                          onTap: () => _layout.canAdd
                              ? _save(
                                  _layout.add(item),
                                  _layout.shortcuts.length,
                                )
                              : _save(
                                  _layout.place(item, _selected),
                                  _selected,
                                ),
                          child: _Tile(
                            page: item,
                            marker: _layout.canAdd
                                ? Icons.add_rounded
                                : Icons.swap_horiz_rounded,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Slots extends StatefulWidget {
  const _Slots({
    required this.layout,
    required this.selected,
    required this.select,
    required this.place,
    required this.remove,
  });
  final BottomLayout layout;
  final int selected;
  final ValueChanged<int> select;
  final void Function(Section, int) place;
  final ValueChanged<Section> remove;

  @override
  State<_Slots> createState() => _SlotsState();
}

class _SlotsState extends State<_Slots> {
  (Section, int)? _hover;

  void _preview(Section? page, int index) {
    final next = page == null ? null : (page, index);
    if (next == _hover) return;
    if (page != null) unawaited(HapticFeedback.selectionClick());
    setState(() => _hover = next);
  }

  @override
  Widget build(BuildContext context) {
    final pages = widget.layout.shortcuts;
    final hover = _hover;
    final target = hover?.$2 ?? widget.selected;
    final dragIndex = pages.indexOf(hover?.$1 ?? Section.home);
    final duration = context.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return Container(
      height: 102,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(26),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final step = box.maxWidth / (pages.length + 2);
          // Keep hit areas fixed while the preview moves. The dragged source
          // stays mounted even as two shortcuts trade places underneath it.
          double position(int index) {
            if (dragIndex >= 0) {
              if (index == target) return step * (dragIndex + 1);
              if (index == dragIndex) return step * (target + 1);
            }
            return step * (index + 1);
          }

          return Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: step,
                child: const _Tile(page: Section.home, pinned: true),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: step,
                child: const _Tile(page: null, pinned: true),
              ),
              for (final (index, page) in pages.indexed)
                AnimatedPositioned(
                  key: ValueKey(page),
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  top: 1,
                  bottom: 1,
                  left: position(index) + 2,
                  width: step - 4,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _DraggablePage(
                        key: ValueKey('nav-slot-${page.name}'),
                        item: page,
                        onTap: () => widget.select(index),
                        child: _Tile(
                          page:
                              hover != null && dragIndex < 0 && target == index
                              ? hover.$1
                              : page,
                          active: target == index,
                        ),
                      ),
                      if (widget.layout.canRemove && hover == null)
                        Positioned(
                          top: 0,
                          right: 0,
                          width: 34,
                          height: 34,
                          child: IconButton(
                            key: ValueKey('nav-remove-${page.name}'),
                            tooltip: context.l10n.navRemove(
                              page.label(context.l10n),
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: () => widget.remove(page),
                            icon: Icon(
                              Icons.remove_circle_rounded,
                              size: 17,
                              color: context.colors.error,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              // Let ordinary taps pass through to the shortcuts below.
              for (var index = 0; index < pages.length; index++)
                Positioned(
                  left: step * (index + 1),
                  top: 0,
                  bottom: 0,
                  width: step,
                  child: DragTarget<Section>(
                    hitTestBehavior: HitTestBehavior.translucent,
                    onWillAcceptWithDetails: (details) {
                      _preview(details.data, index);
                      return true;
                    },
                    onLeave: (_) => _preview(null, index),
                    onAcceptWithDetails: (details) {
                      _preview(null, index);
                      widget.place(details.data, index);
                    },
                    builder: (context, incoming, _) => IgnorePointer(
                      child: AnimatedContainer(
                        duration: duration,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: incoming.isEmpty
                                ? Colors.transparent
                                : context.colors.primary,
                            width: 2,
                          ),
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _DraggablePage extends StatelessWidget {
  const _DraggablePage({
    required this.item,
    required this.onTap,
    required this.child,
    super.key,
  });
  final Section item;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Draggable<Section>(
    data: item,
    maxSimultaneousDrags: 1,
    dragAnchorStrategy: pointerDragAnchorStrategy,
    feedback: FractionalTranslation(
      translation: const Offset(-.5, -.68),
      child: Material(
        color: context.colors.primaryContainer,
        borderRadius: BorderRadius.circular(20),
        elevation: 8,
        child: SizedBox(
          width: 84,
          height: 80,
          child: _Tile(page: item, active: true),
        ),
      ),
    ),
    childWhenDragging: Opacity(opacity: .28, child: child),
    child: Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: child,
      ),
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.page,
    this.pinned = false,
    this.active = false,
    this.marker,
  });
  final Section? page;
  final bool active;
  final bool pinned;
  final IconData? marker;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = pinned
        ? colors.onSurfaceVariant
        : active
        ? colors.onPrimaryContainer
        : colors.onSurface;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: pinned
            ? null
            : active
            ? colors.primaryContainer
            : colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Stack(
        alignment: Alignment.center,
        fit: StackFit.expand,
        children: [
          if (pinned || marker != null)
            Positioned(
              right: 8,
              top: 8,
              child: Icon(
                pinned ? Icons.lock_outline_rounded : marker,
                size: pinned ? 13 : 16,
                semanticLabel: pinned ? context.l10n.fixedDestination : null,
                color: colors.onSurfaceVariant,
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 9, 4, 0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  page?.icon ?? Icons.more_horiz_rounded,
                  color: active ? colors.primary : color,
                  size: 23,
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 18,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      page?.label(context.l10n) ?? context.l10n.more,
                      style: context.type.labelMedium?.copyWith(color: color),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
