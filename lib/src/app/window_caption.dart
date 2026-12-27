import 'dart:math' as math;

import 'package:luma/luma_ui.dart';
import 'package:luma/src/app/windows_desktop.dart';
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
    final media = MediaQuery.of(context);
    final size = media.size;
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
                      '异锁图鉴 · Deadlock Atlas',
                      style: context.type.labelMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                      textScaler: TextScaler.noScaling,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                  _Action(
                    name: state.pinned ? '取消置顶' : '窗口置顶',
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
                    name: '最小化',
                    invoke: desktop.minimize,
                    icon: const _Glyph(0xE921),
                  ),
                  _Action(
                    name: state.maximized ? '还原' : '最大化',
                    invoke: desktop.toggleMaximize,
                    hovered: state.hoverMax,
                    icon: _Glyph(state.maximized ? 0xE923 : 0xE922),
                  ),
                  _Action(
                    name: '关闭窗口',
                    invoke: desktop.closeWindow,
                    destructive: true,
                    icon: const _Glyph(0xE8BB),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: MediaQuery(
            data: media.copyWith(
              size: Size(size.width, math.max(0, size.height - height)),
            ),
            child: child,
          ),
        ),
      ],
    );
  }
}

class _Glyph extends StatelessWidget {
  const _Glyph(this.code);
  final int code;
  @override
  Widget build(BuildContext context) => Text(
    String.fromCharCode(code),
    textScaler: TextScaler.noScaling,
    style: TextStyle(
      color: IconTheme.of(context).color,
      fontFamily: 'Segoe MDL2 Assets',
      fontSize: 10,
      height: 1,
    ),
  );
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
