import 'package:flutter/widgets.dart';
import 'package:luma/src/ui/theme.dart';
import 'package:material_ui/material_ui.dart' show TooltipVisibility;

/// 宽度连续变化时，只有列数、布局方向等选项变化才重新构造子树。
/// 父组件更新、系统字号变化都会重新选择；子组件仍正常接收每帧的约束。
class LumaResponsive<T extends Object> extends StatelessWidget {
  const LumaResponsive({
    required this.select,
    required this.builder,
    this.scaleWithText = true,
    super.key,
  });

  final bool scaleWithText;
  final T Function(double width) select;
  final Widget Function(T layout) builder;

  @override
  Widget build(BuildContext context) {
    final scale = scaleWithText
        ? MediaQuery.textScalerOf(context).scale(14) / 14
        : 1.0;
    T? previous;
    Widget? content;
    return LayoutBuilder(
      builder: (_, bounds) {
        final layout = select(bounds.maxWidth / scale);
        if (previous != layout) {
          content = builder(layout);
          previous = layout;
        }
        return content!;
      },
    );
  }
}

/// 保留已访问页面和滚动位置，让不可见的页面沿用上一次显示时的约束。
/// 用在 IndexedStack 内部，避免窗口缩放或侧栏动画触发所有后台页面重排。
class LumaRetainedPage extends StatefulWidget {
  const LumaRetainedPage({
    required this.active,
    this.compact,
    required this.child,
    super.key,
  });
  final bool active;
  final bool? compact;
  final Widget child;
  @override
  State<LumaRetainedPage> createState() => _LumaRetainedPageState();
}

class _LumaRetainedPageState extends State<LumaRetainedPage> {
  Size? _size;
  bool? _compact;
  @override
  Widget build(BuildContext context) {
    // 切换紧凑布局时，后台列表在下次可见时再接收新的密度。
    if (widget.active || _compact == null) _compact = widget.compact;
    final page = TickerMode(
      enabled: widget.active,
      child: ExcludeFocus(
        excluding: !widget.active,
        // 气泡绘制在全局 Overlay 上，切页时移除它，不能依赖已暂停的退场动画。
        child: TooltipVisibility(
          visible: widget.active,
          child: RepaintBoundary(
            child: _compact == null
                ? widget.child
                : LumaDensityScope(compact: _compact!, child: widget.child),
          ),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (_, constraints) {
        if (widget.active || _size == null) _size = constraints.biggest;
        final size = _size!;
        return OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: size.width,
          maxWidth: size.width,
          minHeight: size.height,
          maxHeight: size.height,
          child: page,
        );
      },
    );
  }
}
