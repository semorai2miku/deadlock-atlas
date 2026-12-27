import 'dart:async';

import 'package:flutter/services.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/navigation.dart';
import 'package:luma/src/desk/sidebar.dart';
import 'package:luma/src/desk/state.dart' show AtlasScope;
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// A gesture moves the highlight locally. Mount only the page the user
/// actually lands on, so scrubbing never starts intermediate requests.
class BottomNavigation extends StatefulWidget {
  const BottomNavigation({
    required this.active,
    required this.layout,
    super.key,
  });
  final Section active;
  final BottomLayout layout;

  @override
  State<BottomNavigation> createState() => _BottomNavigationState();
}

class _BottomNavigationState extends State<BottomNavigation> {
  double? _position;
  bool _showingMenu = false;

  @override
  void didUpdateWidget(BottomNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.layout != widget.layout ||
        oldWidget.active != widget.active) {
      _position = null;
    }
  }

  Future<void> _choose(int index) async {
    final desk = AtlasScope.read(context);
    final pages = widget.layout.pages;
    FocusManager.instance.primaryFocus?.unfocus();
    Tooltip.dismissAllToolTips();
    if (index < pages.length) {
      desk.select(pages[index]);
      return;
    }
    if (_showingMenu) return;
    _showingMenu = true;
    try {
      final choice = await showModalBottomSheet<Section>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        builder: (sheet) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            children: [
              for (final section in widget.layout.others)
                ListTile(
                  key: ValueKey('more-${section.name}'),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  leading: Icon(section.icon),
                  title: Text(section.label(sheet.l10n)),
                  selected: section == widget.active,
                  selectedTileColor: sheet.colors.primaryContainer,
                  onTap: () => Navigator.pop(sheet, section),
                ),
            ],
          ),
        ),
      );
      if (mounted && choice != null) desk.select(choice);
    } finally {
      _showingMenu = false;
    }
  }

  void _slide(double x, double step, int count) {
    final next = (x / step - .5).clamp(0.0, count - 1.0);
    if (next == _position) return;
    if (_position != null && _position!.round() != next.round()) {
      unawaited(HapticFeedback.selectionClick());
    }
    setState(() => _position = next);
  }

  @override
  Widget build(BuildContext context) {
    final pages = widget.layout.pages;
    final count = pages.length + 1;
    final index = pages.indexOf(widget.active);
    final target = _position ?? (index < 0 ? pages.length : index).toDouble();
    final selected = target.round();
    final duration = context.reduceMotion || _position != null
        ? Duration.zero
        : const Duration(milliseconds: 190);
    final colors = context.colors;
    return SafeArea(
      top: false,
      minimum: EdgeInsets.fromLTRB(
        10,
        6,
        10,
        // Android may reserve more space for horizontal system gestures
        // than it does for the visible navigation handle.
        MediaQuery.systemGestureInsetsOf(context).bottom
            .clamp(8.0, double.infinity),
      ),
      child: Material(
        color: colors.surfaceContainerHigh,
        elevation: 6,
        shadowColor: colors.shadow.withValues(alpha: .42),
        surfaceTintColor: Colors.transparent,
        shape: StadiumBorder(side: BorderSide(color: context.luma.line)),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: SizedBox(
            height: 54,
            child: LayoutBuilder(
              builder: (context, box) {
                final step = box.maxWidth / count;
                return Listener(
                  onPointerCancel: (_) {
                    if (_position != null) setState(() => _position = null);
                  },
                  child: GestureDetector(
                    key: const Key('bottom-navigation'),
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (e) =>
                        _slide(e.localPosition.dx, step, count),
                    onHorizontalDragUpdate: (e) =>
                        _slide(e.localPosition.dx, step, count),
                    onHorizontalDragCancel: () =>
                        setState(() => _position = null),
                    onHorizontalDragEnd: (_) {
                      final end = _position?.round();
                      setState(() => _position = null);
                      if (end != null) unawaited(_choose(end));
                    },
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        AnimatedPositioned(
                          key: const Key('bottom-indicator'),
                          curve: Curves.easeOutCubic,
                          duration: duration,
                          top: 0,
                          bottom: 0,
                          left: target * step,
                          width: step,
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              color: colors.primaryContainer,
                              shape: const StadiumBorder(),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (var i = 0; i < count; i++)
                              Expanded(
                                child: _Destination(
                                  key: i == pages.length
                                      ? const Key('more-pages')
                                      : ValueKey('bottom-${pages[i].name}'),
                                  section: pages.elementAtOrNull(i),
                                  selected: i == selected,
                                  onTap: () => unawaited(_choose(i)),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Destination extends StatelessWidget {
  const _Destination({
    required this.section,
    required this.selected,
    required this.onTap,
    super.key,
  });
  final Section? section;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? context.colors.onPrimaryContainer
        : context.colors.onSurfaceVariant;
    final title = section?.label(context.l10n) ?? context.l10n.more;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              section?.icon ?? Icons.more_horiz_rounded,
              color: color,
              size: 23,
            ),
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: SizedBox(
                height: 17,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    title,
                    maxLines: 1,
                    style: context.type.labelMedium?.copyWith(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
