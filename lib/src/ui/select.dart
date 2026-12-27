import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:luma/src/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

/// 桌面单选框。关闭时只构造选中项，展开后只创建视口附近的行。
class LumaSelect<T> extends StatefulWidget {
  const LumaSelect({
    required this.value,
    required this.options,
    required this.label,
    required this.onChanged,
    this.leading,
    this.width = 116,
    this.menuWidth,
    this.accent = false,
    this.matches,
    this.searchHint,
    this.searchKey,
    this.optionKey,
    super.key,
  });

  final T value;
  final List<T> options;
  final String Function(T) label;
  final ValueChanged<T> onChanged;
  final Widget Function(T)? leading;
  final double width;
  final double? menuWidth;
  final bool accent;
  final bool Function(T, String)? matches;
  final String? searchHint;
  final Key? searchKey;
  final Key Function(T)? optionKey;

  @override
  State<LumaSelect<T>> createState() => _LumaSelectState<T>();
}

class _LumaSelectState<T> extends State<LumaSelect<T>>
    with SingleTickerProviderStateMixin {
  final _menu = MenuController();
  final _focus = FocusNode();
  final _popupFocus = FocusNode();
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 135),
    reverseDuration: const Duration(milliseconds: 85),
  );
  late final _curve = _motion.drive(CurveTween(curve: Curves.easeOutCubic));
  bool _instant = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _instant = context.reduceMotion;
  }

  void _open(Offset? position, VoidCallback show) {
    if (!_menu.isOpen) show();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          _menu.isOpen &&
          _motion.status != AnimationStatus.reverse) {
        _popupFocus.requestFocus();
      }
    });
    if (_instant) {
      _motion.value = 1;
    } else {
      unawaited(_motion.forward());
    }
  }

  Future<void> _close(VoidCallback hide) async {
    if (!_instant && !_motion.isDismissed) {
      try {
        await _motion.reverse().orCancel;
      } on TickerCanceled {
        return;
      }
    } else {
      _motion.value = 0;
    }
    if (mounted && _menu.isOpen) hide();
  }

  void _toggle() {
    if (widget.options.isEmpty) return;
    if (_menu.isOpen && _motion.status != AnimationStatus.reverse) {
      _menu.close();
    } else {
      _menu.open();
    }
  }

  void _select(T value) {
    _focus.requestFocus();
    _menu.close();
    if (value != widget.value) widget.onChanged(value);
  }

  @override
  void dispose() {
    _motion.dispose();
    _focus.dispose();
    _popupFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final color = widget.accent
        ? context.colors.primary
        : context.colors.onSurface;
    final icon = widget.leading?.call(widget.value);
    return RawMenuAnchor(
      controller: _menu,
      childFocusNode: _focus,
      onOpenRequested: _open,
      onCloseRequested: _close,
      overlayBuilder: (context, info) => _overlay(context, info, scale),
      builder: (context, menu, _) => Semantics(
        expanded: menu.isOpen,
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowDown): _toggle,
            const SingleActivator(LogicalKeyboardKey.arrowUp): _toggle,
          },
          child: SizedBox(
            width: widget.width * scale.clamp(1.0, 1.45),
            child: OutlinedButton(
              focusNode: _focus,
              onPressed: widget.options.isEmpty ? null : _toggle,
              style: OutlinedButton.styleFrom(
                foregroundColor: color,
                backgroundColor: widget.accent
                    ? context.luma.selection
                    : context.luma.inset,
                side: BorderSide(
                  color: menu.isOpen
                      ? context.colors.primary
                      : context.luma.line,
                ),
                minimumSize: const Size(0, 40),
                visualDensity: VisualDensity.standard,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: icon == null ? 9 : 7,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
                textStyle: context.type.bodyMedium,
                animationDuration: _instant
                    ? Duration.zero
                    : const Duration(milliseconds: 90),
              ),
              child: Row(
                children: [
                  if (icon != null) ...[icon, const SizedBox(width: 9)],
                  Expanded(
                    child: Text(
                      widget.label(widget.value),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                  const SizedBox(width: 3),
                  RotationTransition(
                    turns: _curve.drive(Tween(begin: 0.0, end: .5)),
                    child: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _overlay(BuildContext context, RawMenuOverlayInfo info, double scale) {
    const space = 8.0, gap = 5.0;
    final anchor = info.anchorRect;
    final view = info.overlaySize;
    final width = math.min(
      math.max(0.0, view.width - 2 * space),
      math.max(anchor.width, (widget.menuWidth ?? 150) * scale.clamp(1.0, 1.6)),
    );
    final row = math.max(widget.leading == null ? 38.0 : 44.0, 23 * scale + 12);
    final search = widget.matches == null
        ? 0.0
        : math.max(56.0, 23 * scale + 28);
    final wanted = math.min(widget.options.length, 7) * row + search + 12;
    final below =
        view.height -
        MediaQuery.viewInsetsOf(context).bottom -
        anchor.bottom -
        gap -
        space;
    final above = anchor.top - gap - space;
    final up = below < wanted && above > below;
    final height = math.min(wanted, up ? above : below);
    if (height <= 12 || width <= 0) return const SizedBox.shrink();
    final left = anchor.left.clamp(
      space,
      math.max(space, view.width - width - space),
    );
    final top = up ? anchor.top - gap - height : anchor.bottom + gap;
    return Stack(
      children: [
        Positioned(
          left: left.toDouble(),
          top: top,
          width: width,
          height: height,
          child: TapRegion(
            groupId: info.tapRegionGroupId,
            onTapOutside: (_) => _menu.close(),
            child: FadeTransition(
              opacity: _curve,
              child: SlideTransition(
                position: _curve.drive(
                  Tween(
                    begin: Offset(0, (up ? 5 : -5) / height),
                    end: Offset.zero,
                  ),
                ),
                child: RepaintBoundary(
                  child: Material(
                    key: const Key('luma-options'),
                    color: context.luma.panel,
                    elevation: 6,
                    shadowColor: Colors.black.withValues(alpha: .36),
                    shape: RoundedRectangleBorder(
                      side: BorderSide(color: context.luma.line),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _Choices<T>(
                      select: widget,
                      focusNode: _popupFocus,
                      onSelect: _select,
                      onCancel: () {
                        _focus.requestFocus();
                        _menu.close();
                      },
                      extent: row,
                      height: height - 12,
                      searchHeight: search,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Choices<T> extends StatefulWidget {
  const _Choices({
    required this.select,
    required this.focusNode,
    required this.onSelect,
    required this.onCancel,
    required this.extent,
    required this.height,
    required this.searchHeight,
  });
  final LumaSelect<T> select;
  final FocusNode focusNode;
  final ValueChanged<T> onSelect;
  final VoidCallback onCancel;
  final double extent, height, searchHeight;

  @override
  State<_Choices<T>> createState() => _ChoicesState<T>();
}

class _ChoicesState<T> extends State<_Choices<T>> {
  LumaSelect<T> get select => widget.select;
  bool get searchable =>
      select.matches != null &&
      widget.height >= widget.searchHeight + widget.extent;
  double get viewport => widget.height - (searchable ? widget.searchHeight : 0);
  String _query = '';
  late int _index = math.max(0, select.options.indexOf(select.value));
  late final _scroll = ScrollController(
    initialScrollOffset: _offset(_index, select.options.length),
  );

  List<T> get _items => _query.isEmpty
      ? select.options
      : select.options.where((item) => select.matches!(item, _query)).toList();

  double _offset(int index, int count) =>
      (widget.extent * (index + .5) - viewport / 2).clamp(
        0.0,
        math.max(0.0, count * widget.extent - viewport),
      );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _move(int index, int count) {
    if (count == 0) return;
    setState(() => _index = index.clamp(0, count - 1));
    if (!_scroll.hasClients) return;
    final top = widget.extent * _index;
    final bottom = top + widget.extent;
    if (top < _scroll.offset) {
      _scroll.jumpTo(top);
    } else if (bottom > _scroll.offset + viewport) {
      _scroll.jumpTo(bottom - viewport);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    void submit() {
      if (_index < items.length) widget.onSelect(items[_index]);
    }

    return Focus(
      focusNode: searchable ? null : widget.focusNode,
      onKeyEvent: (_, key) {
        if (key is KeyUpEvent) return KeyEventResult.ignored;
        switch (key.logicalKey) {
          case LogicalKeyboardKey.escape:
            widget.onCancel();
          case LogicalKeyboardKey.tab:
            widget.onCancel();
            return KeyEventResult.ignored;
          case LogicalKeyboardKey.arrowUp:
            _move(_index - 1, items.length);
          case LogicalKeyboardKey.arrowDown:
            _move(_index + 1, items.length);
          case LogicalKeyboardKey.home when !searchable:
            _move(0, items.length);
          case LogicalKeyboardKey.end when !searchable:
            _move(items.length - 1, items.length);
          case LogicalKeyboardKey.enter:
          case LogicalKeyboardKey.numpadEnter:
          case LogicalKeyboardKey.space when !searchable:
            submit();
          default:
            return KeyEventResult.ignored;
        }
        return KeyEventResult.handled;
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            if (searchable)
              SizedBox(
                height: widget.searchHeight,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(9, 4, 9, 7),
                  child: TextField(
                    key: select.searchKey,
                    focusNode: widget.focusNode,
                    decoration: InputDecoration(
                      hintText: select.searchHint ?? context.l10n.search,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
                      ),
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    ),
                    onSubmitted: (_) => submit(),
                    onChanged: (s) {
                      if (_scroll.hasClients) _scroll.jumpTo(0);
                      setState(() {
                        _index = 0;
                        _query = s.trim();
                      });
                    },
                  ),
                ),
              ),
            Expanded(
              child: items.isEmpty
                  ? Center(child: Text(context.l10n.noMatches))
                  : ScrollbarTheme(
                      data: ScrollbarTheme.of(context)
                          .copyWith(mainAxisMargin: 6, crossAxisMargin: 1),
                      child: ListView.builder(
                        padding: EdgeInsets.zero,
                        primary: false,
                        controller: _scroll,
                        itemCount: items.length,
                        itemExtent: widget.extent,
                        itemBuilder: (context, i) =>
                            _option(items[i], i == _index),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _option(T value, bool focused) {
    final selected = select.value == value;
    final leading = select.leading?.call(value);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 1, 9, 1),
      child: Semantics(
        selected: selected,
        focused: focused,
        button: true,
        child: Ink(
          decoration: BoxDecoration(
            color: focused ? context.luma.selection : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: InkWell(
            key: select.optionKey?.call(value),
            canRequestFocus: false,
            borderRadius: BorderRadius.circular(8),
            onTap: () => widget.onSelect(value),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9),
              child: Row(
                children: [
                  if (leading != null) ...[leading, const SizedBox(width: 10)],
                  Expanded(
                    child: Text(
                      select.label(value),
                      style: context.type.bodyMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (selected)
                    Icon(
                      Icons.check_rounded,
                      size: 17,
                      color: context.colors.primary,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
