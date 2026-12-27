import 'package:luma/luma_ui.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

extension SectionLabel on Section {
  String label(AtlasStrings l10n) => switch (this) {
    Section.home => l10n.home,
    Section.profile => l10n.account,
    Section.matches => l10n.search,
    Section.stats => l10n.statistics,
    Section.leaderboard => l10n.rankings,
    Section.catalog => l10n.wiki,
    Section.guides => l10n.builds,
    Section.updates => l10n.updates,
    Section.settings => l10n.settings,
    Section.about => l10n.about,
  };
  IconData get icon => switch (this) {
    Section.home => Icons.dashboard_rounded,
    Section.matches => Icons.search_rounded,
    Section.stats => Icons.stacked_line_chart_rounded,
    Section.leaderboard => Icons.emoji_events_outlined,
    Section.updates => Icons.article_outlined,
    Section.profile => Icons.person_outline_rounded,
    Section.catalog => Icons.menu_book_rounded,
    Section.guides => Icons.layers_outlined,
    Section.settings => Icons.settings_outlined,
    Section.about => Icons.info_outline_rounded,
  };
}

/// 导航图标始终位于同一列。文字使用固定宽度、渐隐和裁切，收展时不会重新换行。
class AtlasSidebar extends StatelessWidget {
  const AtlasSidebar({
    required this.expanded,
    required this.section,
    required this.onToggle,
    required this.select,
    super.key,
  });

  final bool expanded;
  final Section section;
  final VoidCallback onToggle;
  final ValueChanged<Section> select;
  static const rail = 68.0;
  static const full = 222.0;

  @override
  Widget build(BuildContext context) {
    final dark = context.colors.brightness == Brightness.dark;
    final panel = dark ? const Color(0xFF1C1C1F) : context.luma.panel;
    final selected = context.luma.selection;
    final slide = context.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 205);

    Widget item(Section s) {
      final active = section == s;
      final tint = active
          ? context.colors.onSurface
          : context.colors.onSurfaceVariant;
      return _RailRow(
        label: s.label(context.l10n),
        expanded: expanded,
        color: tint,
        icon: s.icon,
        active: active,
        background: active ? selected : Colors.transparent,
        onTap: () => select(s),
      );
    }

    final buttons = Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: rail,
                  height: 48,
                  child: Center(
                    child: IconButton(
                      key: const Key('sidebar-toggle'),
                      tooltip: expanded
                          ? context.l10n.collapseSidebar
                          : context.l10n.expandSidebar,
                      onPressed: onToggle,
                      icon: _DockIcon(
                        expanded: expanded,
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            for (final s in Section.values)
              if (s != Section.settings && s != Section.about) item(s),
          ],
        ),
        Column(
          children: [
            const SizedBox(height: 22),
            SizedBox(
              height: 58,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Positioned(
                    left: 14,
                    width: expanded ? 144 : 40,
                    height: 40,
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.centerLeft,
                        minWidth: 144,
                        maxWidth: 144,

                        child: context.isEnglish
                            ? Row(
                                key: const Key('sidebar-logo'),
                                children: [
                                  Image.asset(
                                    'assets/brand/atlas-icon.png',
                                    width: 40,
                                    height: 40,
                                    excludeFromSemantics: true,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Deadlock\nAtlas',
                                      semanticsLabel: context.l10n.brand,
                                      style: context.type.labelLarge?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        height: 1.06,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : Image.asset(
                                'assets/brand/atlas-logo-${dark ? 'dark' : 'light'}.png',
                                key: const Key('sidebar-logo'),
                                width: 144,
                                height: 40,
                                semanticLabel: context.l10n.brand,
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            item(Section.settings),
            item(Section.about),
            const SizedBox(height: 14),
          ],
        ),
      ],
    );
    final content = LayoutBuilder(
      builder: (_, bounds) => SingleChildScrollView(
        primary: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: bounds.maxHeight),
          child: buttons,
        ),
      ),
    );

    return TweenAnimationBuilder<double>(
      tween: Tween(end: expanded ? full : rail),
      duration: slide,
      curve: Curves.easeOutCubic,
      builder: (context, width, child) => SizedBox(
        key: const Key('sidebar'),
        width: width,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: panel,
            border: Border(right: BorderSide(color: context.luma.line)),
          ),
          child: ClipRect(child: child),
        ),
      ),
      child: content,
    );
  }
}

class _DockIcon extends StatelessWidget {
  const _DockIcon({required this.expanded, required this.color});
  final bool expanded;
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: expanded ? 8.5 : 5.5),
    duration: context.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 180),
    curve: Curves.easeOutCubic,
    builder: (context, divider, _) => CustomPaint(
      size: const Size.square(24),
      painter: _DockPainter(color, divider),
    ),
  );
}

class _DockPainter extends CustomPainter {
  const _DockPainter(this.tint, this.divider);
  final Color tint;
  final double divider;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..color = tint;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(1.5, 3, 21, 18),
        const Radius.circular(4),
      ),
      pen,
    );
    canvas.drawLine(Offset(divider, 3.5), Offset(divider, 20.5), pen);
    pen.strokeWidth = 1.4;
    for (final y in [8.0, 12.0, 16.0]) {
      canvas.drawLine(Offset(3.75, y), Offset(divider - 1.75, y), pen);
    }
  }

  @override
  bool shouldRepaint(_DockPainter old) =>
      tint != old.tint || divider != old.divider;
}

class _RailRow extends StatelessWidget {
  const _RailRow({
    required this.expanded,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.active = false,
    this.background = Colors.transparent,
  });
  final bool expanded;
  final String label;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;
  final bool active;
  final Color background;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(11));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      child: Semantics(
        label: expanded ? label : null,
        button: true,
        selected: active,
        child: Tooltip(
          message: expanded ? '' : label,
          child: Material(
            color: background,
            animationDuration: context.reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 115),
            borderRadius: radius,
            child: InkWell(
              onTap: onTap,
              borderRadius: radius,
              child: SizedBox(
                height: 32 + context.luma.gap,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    if (active)
                      Positioned(
                        left: 0,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: context.colors.primary,
                            borderRadius: const BorderRadius.all(
                              Radius.circular(3),
                            ),
                          ),
                          child: const SizedBox(width: 4, height: 20),
                        ),
                      ),
                    Positioned(
                      left: 0,
                      width: AtlasSidebar.rail - 10,
                      child: Icon(
                        icon,
                        key: ValueKey('nav-$label'),
                        size: 23,
                        color: color,
                      ),
                    ),
                    Positioned(
                      left: 61,
                      width: 149,
                      child: AnimatedSwitcher(
                        duration: context.reduceMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 120),
                        child: expanded
                            ? Align(
                                alignment: Alignment.centerLeft,
                                child: ExcludeSemantics(
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.type.bodyLarge?.copyWith(
                                      color: color,
                                      fontWeight: active
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
