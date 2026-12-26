import 'dart:async';

import 'package:flutter/services.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/desk/catalog_page.dart';
import 'package:luma/src/desk/guides_page.dart';
import 'package:luma/src/desk/home_page.dart';
import 'package:luma/src/desk/matches_page.dart';
import 'package:luma/src/desk/motion.dart';
import 'package:luma/src/desk/profile.dart';
import 'package:luma/src/desk/sidebar.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/stats_page.dart';
import 'package:luma/src/desk/updates_page.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

class AtlasShell extends StatelessWidget {
  const AtlasShell({
    required this.appearance,
    required this.onAppearance,
    required this.appearanceIssue,
    super.key,
  });
  final Appearance appearance;
  final ValueChanged<Appearance> onAppearance;
  final bool appearanceIssue;

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    if (!desk.ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final dark = context.colors.brightness == Brightness.dark;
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
          _content(desk, dark, layout.bottom, layout.expanded, layout.gap),
    );
  }

  Widget _content(
    AtlasState desk,
    bool dark,
    bool bottom,
    bool expanded,
    double gap,
  ) {
    void toggle() =>
        onAppearance(appearance.copyWith(sidebarExpanded: !expanded));
    final views = <Section, Widget>{
      Section.home: const HomePage(),
      Section.profile: const ProfilePage(),
      Section.matches: const MatchesPage(),
      Section.stats: const StatsPage(),
      Section.catalog: const CatalogPage(),
      Section.guides: const GuidesPage(),
      Section.updates: const UpdatesPage(),
      Section.settings: LumaDensityScope(
        compact: appearance.compact,
        animate: true,
        child: _Settings(
          appearance: appearance,
          onChange: onAppearance,
          issue: appearanceIssue,
        ),
      ),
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
          builder: (context, active, _) => Scaffold(
            bottomNavigationBar: bottom ? _CompactBar(active) : null,
            body: SafeArea(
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
                        onTheme: () => onAppearance(
                          appearance.copyWith(
                            mode: dark
                                ? AppearanceMode.light
                                : AppearanceMode.dark,
                          ),
                        ),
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
                                  title: '本机资料读取失败，暂时不能保存',
                                  trailing: TextButton(
                                    onPressed: () => unawaited(desk.start()),
                                    child: const Text('重试'),
                                  ),
                                ),
                              Expanded(
                                child: SectionTransition(
                                  selection: active,
                                  child: IndexedStack(
                                    key: ValueKey(desk.revision),
                                    index: active.index,
                                    sizing: StackFit.expand,
                                    children: [
                                      for (final id in Section.values)
                                        if (desk.mountedPages.contains(id))
                                          LumaRetainedPage(
                                            active: id == active,
                                            compact: id == Section.settings
                                                ? null
                                                : appearance.compact,
                                            child: views[id]!,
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
    );
  }
}

class _CompactBar extends StatelessWidget {
  const _CompactBar(this.active);
  final Section active;
  static const visible = 4;

  Future<void> _choose(BuildContext context, int index) async {
    final desk = AtlasScope.read(context);
    if (index < visible) {
      desk.select(Section.values[index]);
      return;
    }
    final choice = await showModalBottomSheet<Section>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final section in Section.values.skip(visible))
              ListTile(
                leading: Icon(section.icon),
                title: Text(section.nameZh),
                selected: section == active,
                onTap: () => Navigator.pop(context, section),
              ),
          ],
        ),
      ),
    );
    if (context.mounted && choice != null) desk.select(choice);
  }

  @override
  Widget build(BuildContext context) => NavigationBar(
    height: 64,
    selectedIndex: active.index.clamp(0, visible),
    animationDuration: context.reduceMotion ? Duration.zero : null,
    labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
    onDestinationSelected: (index) => _choose(context, index),
    destinations: [
      for (final section in Section.values.take(visible))
        NavigationDestination(icon: Icon(section.icon), label: section.nameZh),
      NavigationDestination(
        key: const Key('more-pages'),
        icon: const Icon(Icons.more_horiz_rounded),
        label: active.index >= visible ? active.nameZh : '更多',
        tooltip: '更多页面',
      ),
    ],
  );
}

class _Settings extends StatelessWidget {
  const _Settings({
    required this.appearance,
    required this.onChange,
    required this.issue,
  });
  final Appearance appearance;
  final ValueChanged<Appearance> onChange;
  final bool issue;

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    return ReadingPage(
      children: [
        const PageHead('设置'),
        if (issue) const Text('外观偏好暂时无法保存'),
        LumaPanel(
          title: '外观',
          child: LumaGroup(
            children: [
              LumaTile(
                icon: Icons.contrast_rounded,
                title: '主题',
                trailing: DropdownButton<AppearanceMode>(
                  value: appearance.mode,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(
                      value: AppearanceMode.system,
                      child: Text('跟随系统'),
                    ),
                    DropdownMenuItem(
                      value: AppearanceMode.light,
                      child: Text('浅色'),
                    ),
                    DropdownMenuItem(
                      value: AppearanceMode.dark,
                      child: Text('深色'),
                    ),
                  ],
                  onChanged: (mode) =>
                      onChange(appearance.copyWith(mode: mode)),
                ),
              ),
              LumaSwitchTile(
                icon: Icons.view_compact_outlined,
                title: '紧凑布局',
                value: appearance.compact,
                onChanged: (v) => onChange(appearance.copyWith(compact: v)),
              ),
              LumaSwitchTile(
                icon: Icons.animation_rounded,
                title: '过渡动画',
                subtitle: '应用打开与关闭、页面切换和侧边栏收展',
                value: appearance.animate,
                onChanged: (v) => onChange(appearance.copyWith(animate: v)),
              ),
            ],
          ),
        ),
        SizedBox(height: context.luma.gap),
        LumaPanel(
          title: '本地数据',
          child: LumaGroup(
            children: [
              LumaTile(
                icon: Icons.history_rounded,
                title: '清除最近查询',
                subtitle: '保留关联账号和我的出装',
                onTap: () async {
                  if (!await ask(
                    context,
                    '清除最近查询？',
                    '这会移除本机保存的玩家查询记录。',
                    '清除',
                  )) {
                    return;
                  }
                  final ok = await desk.change((old) {
                    for (final id in old.recent) {
                      old = old.forget(id);
                    }
                    return old;
                  });
                  if (context.mounted) {
                    notifyUser(context, ok ? '已清除查询记录' : '无法清除查询记录');
                  }
                },
              ),
              LumaTile(
                icon: Icons.cleaning_services_outlined,
                title: '清理缓存',
                subtitle: '移除战绩、英雄资料及图标，下次查看时重新获取',
                onTap: () async {
                  if (!await ask(
                    context,
                    '清理本机缓存？',
                    '清理后需要联网才能再次查看资料。保留关联账号、我的出装和偏好。',
                    '清理',
                  )) {
                    return;
                  }
                  if (!context.mounted) return;
                  final host = ScaffoldMessenger.of(context);
                  try {
                    await desk.clearCache();
                    if (host.mounted) {
                      host.showSnackBar(
                        const SnackBar(content: Text('本机缓存已清理')),
                      );
                    }
                  } on Exception {
                    if (context.mounted) notifyUser(context, '无法清理缓存');
                  }
                },
              ),
            ],
          ),
        ),
        SizedBox(height: context.luma.gap),
        const LumaPanel(
          title: '关于异锁图鉴',
          child: SelectableText(
            'Deadlock Atlas  0.3.0  ·  Windows 预览版\n\n非官方玩家数据工具。战绩和游戏资料来自 Deadlock API，仅展示已收录的数据，最近结束的对局可能延迟出现。\n\n应用只在你主动识别时读取本机 Steam 当前账号的数字 ID。查询玩家时会把该 ID 发送给 api.deadlock-api.com。搜索时会把输入的昵称或数字 ID 交给 Deadlock API。公开头像由 Steam 提供，中文更新来自 B 站专栏。首页布局、关联和出装副本仅保存在本机。',
          ),
        ),
      ],
    );
  }
}
