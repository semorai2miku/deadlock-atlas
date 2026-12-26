import 'package:luma/src/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

@immutable
class LumaDestination {
  const LumaDestination({
    required this.label,
    required this.title,
    required this.icon,
    required this.activeIcon,
  });

  final String label;
  final String title;
  final IconData icon;
  final IconData activeIcon;
}

/// 窄窗口用底栏，中等宽度折叠侧栏。内容区域保持相同的元素身份。
class LumaShell extends StatelessWidget {
  const LumaShell({
    required this.destinations,
    required this.index,
    required this.onSelect,
    required this.brand,
    required this.mark,
    required this.body,
    this.actions,
    this.footer,
    super.key,
  }) : assert(destinations.length >= 2),
       assert(index >= 0 && index < destinations.length);

  final List<LumaDestination> destinations;
  final int index;
  final ValueChanged<int> onSelect;
  final String brand;
  final Widget mark;
  final Widget body;
  final Widget? actions;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final width = bounds.maxWidth;
      final bottom = width < 680 || bounds.maxHeight < 310;
      final expanded = width >= 1020;
      return Scaffold(
        bottomNavigationBar: bottom
            ? NavigationBar(
                selectedIndex: index,
                onDestinationSelected: onSelect,
                destinations: [
                  for (final destination in destinations)
                    NavigationDestination(
                      icon: Icon(destination.icon),
                      selectedIcon: Icon(destination.activeIcon),
                      label: destination.label,
                    ),
                ],
              )
            : null,
        body: SafeArea(
          bottom: !bottom,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!bottom) _sidebar(context, expanded),
              Expanded(
                key: const ValueKey('luma.page'),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1220),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: bottom ? 16 : 32,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _header(context, bottom),
                          Expanded(child: body),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _header(BuildContext context, bool compact) => Padding(
    padding: EdgeInsets.only(top: compact ? 12 : 22, bottom: compact ? 12 : 20),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              destinations[index].title,
              style: compact
                  ? context.type.titleLarge
                  : context.type.headlineSmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        ?actions,
      ],
    ),
  );

  Widget _sidebar(BuildContext context, bool extended) {
    return SizedBox(
      width: extended ? 208 : 84,
      child: Material(
        color: context.luma.panel,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: extended ? 16 : 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(extended ? 11 : 0, 28, 0, 32),
                child: Row(
                  mainAxisAlignment: extended
                      ? MainAxisAlignment.start
                      : MainAxisAlignment.center,
                  children: [
                    SizedBox.square(dimension: 36, child: mark),
                    if (extended) ...[
                      const SizedBox(width: 12),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(brand, style: context.type.titleLarge),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  itemCount: destinations.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 7),
                  itemBuilder: (context, i) => _navItem(context, i, extended),
                ),
              ),
              if (footer != null && extended)
                Padding(
                  padding: const EdgeInsets.only(bottom: 22, top: 8),
                  child: footer,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem(BuildContext context, int i, bool extended) {
    final destination = destinations[i];
    final active = i == index;
    final color = active
        ? context.colors.primary
        : context.colors.onSurfaceVariant;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
    );
    return Semantics(
      button: true,
      selected: active,
      label: destination.title,
      excludeSemantics: true,
      onTap: () => onSelect(i),
      child: Tooltip(
        message: extended ? '' : destination.title,
        child: Material(
          shape: shape,
          color: active ? context.luma.selection : Colors.transparent,
          child: InkWell(
            onTap: () => onSelect(i),
            customBorder: shape,
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: EdgeInsets.symmetric(
                horizontal: extended ? 16 : 0,
                vertical: 8,
              ),
              child: Row(
                mainAxisAlignment: extended
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                children: [
                  Icon(
                    active ? destination.activeIcon : destination.icon,
                    color: color,
                    size: 22,
                  ),
                  if (extended) ...[
                    const SizedBox(width: 13),
                    Expanded(
                      child: Text(
                        destination.title,
                        style: context.type.bodyLarge?.copyWith(
                          fontWeight: active
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 仅在首次访问时挂载页面，隐藏的页面停止动画时钟。
class LumaPageStack extends StatefulWidget {
  const LumaPageStack({required this.index, required this.builders, super.key})
    : assert(index >= 0 && index < builders.length);

  final int index;
  final List<WidgetBuilder> builders;

  @override
  State<LumaPageStack> createState() => _LumaPageStackState();
}

class _LumaPageStackState extends State<LumaPageStack> {
  late final Set<int> _visited = {widget.index};

  @override
  void didUpdateWidget(LumaPageStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _visited.removeWhere((index) => index >= widget.builders.length);
    _visited.add(widget.index);
  }

  @override
  Widget build(BuildContext context) => IndexedStack(
    index: widget.index,
    sizing: StackFit.expand,
    children: [
      for (var i = 0; i < widget.builders.length; i++)
        if (!_visited.contains(i))
          const SizedBox.shrink()
        else
          TickerMode(
            enabled: widget.index == i,
            child: ExcludeFocus(
              excluding: widget.index != i,
              child: Builder(builder: widget.builders[i]),
            ),
          ),
    ],
  );
}
