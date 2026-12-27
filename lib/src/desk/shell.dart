import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/desk/about_page.dart';
import 'package:luma/src/desk/bottom_navigation.dart';
import 'package:luma/src/desk/catalog_page.dart';
import 'package:luma/src/desk/guides_page.dart';
import 'package:luma/src/desk/home_page.dart';
import 'package:luma/src/desk/leaderboard_page.dart';
import 'package:luma/src/desk/matches_page.dart';
import 'package:luma/src/desk/motion.dart';
import 'package:luma/src/desk/profile.dart';
import 'package:luma/src/desk/settings_page.dart';
import 'package:luma/src/desk/sidebar.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/stats_page.dart';
import 'package:luma/src/desk/updates_page.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class AtlasShell extends StatelessWidget {
  const AtlasShell({
    required this.appearance,
    required this.systemAccent,
    required this.supportsTray,
    required this.onAppearance,
    required this.appearanceIssue,
    required this.pageTheme,
    super.key,
  });
  final Appearance appearance;
  final int systemAccent;
  final bool supportsTray;
  final ValueChanged<Appearance> onAppearance;
  final bool appearanceIssue;
  final Widget Function({
    required Key key,
    required bool active,
    required Widget child,
  })
  pageTheme;

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    if (!desk.ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final normalText = MediaQuery.textScalerOf(context).scale(14) < 21;
    return LumaResponsive(
      scaleWithText: false,
      select: (width) => (
        bottom: width < 660,
        expanded: appearance.sidebarExpanded ?? (width >= 990 && normalText),
        gap: width < 660
            ? 14.0
            : width >= 1100
            ? 28.0
            : 21.0,
      ),
      builder: (layout) =>
          _content(desk, layout.bottom, layout.expanded, layout.gap),
    );
  }

  Widget _content(AtlasState desk, bool bottom, bool expanded, double gap) {
    void toggle() =>
        onAppearance(appearance.copyWith(sidebarExpanded: !expanded));
    final views = <Section, Widget>{
      Section.home: const HomePage(),
      Section.profile: const ProfilePage(),
      Section.matches: const MatchesPage(),
      Section.stats: const StatsPage(),
      Section.leaderboard: const LeaderboardPage(),
      Section.catalog: const CatalogPage(),
      Section.guides: const GuidesPage(),
      Section.updates: const UpdatesPage(),
      Section.settings: LumaDensityScope(
        compact: appearance.compact,
        animate: true,
        child: SettingsPage(
          systemAccent: systemAccent,
          supportsTray: supportsTray,
          appearance: appearance,
          onChange: onAppearance,
          issue: appearanceIssue,
        ),
      ),
      Section.about: const AboutPage(),
    };
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            desk.openSearch,
        if (!bottom)
          const SingleActivator(LogicalKeyboardKey.keyB, control: true): toggle,
      },
      child: Focus(
        autofocus: true,
        child: ValueListenableBuilder<Section>(
          valueListenable: desk.navigation,
          builder: (context, active, _) => PopScope<void>(
            canPop:
                defaultTargetPlatform != TargetPlatform.android ||
                active == Section.home,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop ||
                  defaultTargetPlatform != TargetPlatform.android ||
                  active == Section.home) {
                return;
              }
              FocusManager.instance.primaryFocus?.unfocus();
              if (active == Section.matches && desk.current != null) {
                desk.viewPlayer(null);
              } else if (active == Section.guides && desk.personalGuides) {
                desk.showBuilds(desk.selectedHero);
              } else {
                desk.select(Section.home);
              }
            },
            child: Scaffold(
              // 跨过宽窄断点时保留 Scaffold 的布局树，避免重建后台页面。
              extendBody: true,
              bottomNavigationBar: bottom
                  ? BottomNavigation(
                      active: active,
                      layout: desk.library.bottomLayout,
                    )
                  : null,
              body: SafeArea(
                bottom: !bottom,
                child: Row(
                  children: [
                    if (!bottom)
                      LumaDensityScope(
                        compact: appearance.compact,
                        animate: true,
                        child: AtlasSidebar(
                          expanded: expanded,
                          section: active,
                          select: desk.select,
                          onToggle: toggle,
                        ),
                      ),
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1400),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(gap, gap, gap, 0),
                            child: Column(
                              children: [
                                if (desk.libraryError)
                                  LumaTile(
                                    icon: Icons.warning_amber_rounded,
                                    title: context.l10n.saveUnavailable,
                                    trailing: TextButton(
                                      onPressed: () => unawaited(desk.start()),
                                      child: Text(context.l10n.retry),
                                    ),
                                  ),
                                Expanded(
                                  child: SectionTransition(
                                    selection: active,
                                    child: IndexedStack(
                                      index: active.index,
                                      sizing: StackFit.expand,
                                      children: [
                                        for (final id in Section.values)
                                          if (desk.mountedPages.contains(id))
                                            pageTheme(
                                              key: ValueKey((
                                                id,
                                                id == Section.settings
                                                    ? 0
                                                    : desk.revision,
                                              )),
                                              active: id == active,
                                              child: LumaRetainedPage(
                                                active: id == active,
                                                compact: id == Section.settings
                                                    ? null
                                                    : appearance.compact,
                                                child: views[id]!,
                                              ),
                                            )
                                          else
                                            const SizedBox.shrink(),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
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
