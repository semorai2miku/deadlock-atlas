import 'package:luma/luma_ui.dart';
import 'package:material_ui/material_ui.dart';

/// 底栏的实际高度由 Scaffold 提供。只给列表末尾增加避让空间，
/// 让内容可以从翻页器和底栏下方滚过，按钮以外的区域仍能滑动列表。
class PagedViewport extends StatelessWidget {
  const PagedViewport({required this.pager, required this.builder, super.key});

  final Widget? pager;
  final Widget Function(double bottomInset) builder;

  static const _height = 48.0;
  static const _gap = 6.0;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final controls = pager;
    return Stack(
      fit: StackFit.expand,
      children: [
        builder(bottom + (controls == null ? 0 : _height + 2 * _gap)),
        if (controls != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: bottom + _gap,
            height: _height,
            child: Center(
              child: Material(
                key: const Key('floating-pager'),
                elevation: 5,
                shadowColor: context.colors.shadow.withValues(alpha: .38),
                color: context.colors.surfaceContainerHigh,
                surfaceTintColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                  side: BorderSide(color: context.luma.line),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: SizedBox(height: _height, child: controls),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
