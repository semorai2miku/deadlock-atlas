import 'dart:math' as math;

import 'package:luma/luma_ui.dart';
import 'package:luma/src/app/windows_desktop.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// Windows 仍用原生标题栏命中测试处理拖动、双击、贴靠和边框缩放。
/// 与 window_caption.cpp 共用高度与按钮宽度，单位为逻辑像素。
class WindowCaption extends StatelessWidget {
  const WindowCaption({required this.desktop, required this.child, super.key});

  final WindowsDesktop desktop;
  final Widget child;
  static const height = 34.0;
  static const buttonWidth = 46.0;

  @override
  Widget build(BuildContext context) {
    if (!desktop.supported) return child;
    return Column(
      children: [
        ValueListenableBuilder<CaptionState>(
          valueListenable: desktop.caption,
          builder: (context, state, _) => Material(
            color: context.luma.canvas,
            child: SizedBox(
              height: height,
              child: Row(
                children: [
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      context.l10n.appName,
                      style: context.type.labelMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                      textScaler: TextScaler.noScaling,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                  _Action(
                    name: state.pinned ? context.l10n.unpin : context.l10n.pin,
                    invoke: desktop.togglePin,
                    active: state.pinned,
                    icon: Transform.rotate(
                      angle: math.pi / 4,
                      child: Icon(
                        state.pinned
                            ? Icons.push_pin_rounded
                            : Icons.push_pin_outlined,
                        size: 16,
                      ),
                    ),
                  ),
                  _Action(
                    name: context.l10n.minimize,
                    invoke: desktop.minimize,
                    icon: const _Glyph(_Symbol.minimize),
                  ),
                  _Action(
                    name: state.maximized
                        ? context.l10n.restore
                        : context.l10n.maximize,
                    invoke: desktop.toggleMaximize,
                    hovered: state.hoverMax,
                    icon: _Glyph(
                      state.maximized ? _Symbol.restore : _Symbol.maximize,
                    ),
                  ),
                  _Action(
                    name: context.l10n.closeWindow,
                    invoke: desktop.closeWindow,
                    destructive: true,
                    icon: const _Glyph(_Symbol.close),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: Builder(
            builder: (context) {
              final media = MediaQuery.of(context);
              final size = media.size;
              return MediaQuery(
                data: media.copyWith(
                  size: Size(size.width, math.max(0, size.height - height)),
                ),
                child: child,
              );
            },
          ),
        ),
      ],
    );
  }
}

enum _Symbol { minimize, maximize, restore, close }

class _Glyph extends StatelessWidget {
  const _Glyph(this.symbol);
  final _Symbol symbol;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(12),
    painter: _SymbolPainter(
      symbol,
      IconTheme.of(context).color!,
      MediaQuery.devicePixelRatioOf(context),
    ),
  );
}

/// 不依赖私有区字体。把描边放在物理像素中心，避免高分屏上的虚边。
class _SymbolPainter extends CustomPainter {
  const _SymbolPainter(this.symbol, this.color, this.scale);
  final _Symbol symbol;
  final Color color;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final pixels = scale.round().clamp(1, 4);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = pixels / scale;
    double align(double x) =>
        ((x * scale).floor() + (pixels.isOdd ? .5 : 0)) / scale;
    Offset at(double x, double y) => Offset(align(x), align(y));
    switch (symbol) {
      case _Symbol.minimize:
        canvas.drawLine(at(1, 6), at(11, 6), stroke);
      case _Symbol.maximize:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromPoints(at(1, 1), at(11, 11)),
            const Radius.circular(1.4),
          ),
          stroke,
        );
      case _Symbol.restore:
        canvas.drawRect(Rect.fromPoints(at(1, 3), at(9, 11)), stroke);
        final back = Path()
          ..moveTo(align(3), align(3))
          ..lineTo(align(3), align(1))
          ..lineTo(align(11), align(1))
          ..lineTo(align(11), align(9))
          ..lineTo(align(9), align(9));
        canvas.drawPath(back, stroke);
      case _Symbol.close:
        canvas.drawLine(at(1, 1), at(11, 11), stroke);
        canvas.drawLine(at(1, 11), at(11, 1), stroke);
    }
  }

  @override
  bool shouldRepaint(_SymbolPainter old) =>
      symbol != old.symbol || color != old.color || scale != old.scale;
}

class _Action extends StatefulWidget {
  const _Action({
    required this.name,
    required this.invoke,
    required this.icon,
    this.active = false,
    this.hovered = false,
    this.destructive = false,
  });
  final String name;
  final VoidCallback invoke;
  final Widget icon;
  final bool active;
  final bool hovered;
  final bool destructive;
  @override
  State<_Action> createState() => _ActionState();
}

class _ActionState extends State<_Action> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final highlight = _hover || widget.hovered;
    final close = widget.destructive && highlight;
    return Semantics(
      container: true,
      label: widget.name,
      button: true,
      onTap: widget.invoke,
      excludeSemantics: true,
      child: InkWell(
        mouseCursor: SystemMouseCursors.basic,
        onTap: widget.invoke,
        onHover: (hover) => setState(() => _hover = hover),
        hoverColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
        child: Container(
          width: WindowCaption.buttonWidth,
          height: WindowCaption.height,
          alignment: Alignment.center,
          color: close
              ? const Color(0xffc42b1c)
              : highlight
              ? context.colors.onSurface.withValues(alpha: .09)
              : widget.active
              ? context.colors.primary.withValues(alpha: .12)
              : null,
          child: IconTheme.merge(
            data: IconThemeData(
              color: close
                  ? Colors.white
                  : widget.active
                  ? context.colors.primary
                  : context.colors.onSurface,
            ),
            child: widget.icon,
          ),
        ),
      ),
    );
  }
}
