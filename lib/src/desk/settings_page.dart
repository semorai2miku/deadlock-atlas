import 'package:luma/luma_ui.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/desk/motion.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/theme_settings.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

enum _Page {
  general('通用'),
  appearance('外观'),
  storage('本地数据');

  const _Page(this.title);
  final String title;
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    required this.appearance,
    required this.onChange,
    required this.issue,
    required this.systemAccent,
    required this.quit,
    super.key,
  });

  final Appearance appearance;
  final ValueChanged<Appearance> onChange;
  final bool issue;
  final int systemAccent;
  final VoidCallback? quit;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  _Page _page = _Page.general;

  @override
  Widget build(BuildContext context) {
    final gap = context.luma.gap;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PageHead('设置'),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final page in _Page.values)
              ChoiceChip(
                key: ValueKey('settings-${page.name}'),
                showCheckmark: false,
                selected: _page == page,
                label: Text(page.title),
                onSelected: (_) => setState(() => _page = page),
              ),
          ],
        ),
        SizedBox(height: gap),
        if (widget.issue)
          Text('设置暂时无法保存', style: TextStyle(color: context.colors.error)),
        Expanded(
          child: SectionTransition(
            selection: _page,
            child: SingleChildScrollView(
              key: PageStorageKey(_page),
              padding: EdgeInsets.only(bottom: gap),
              child: switch (_page) {
                _Page.general => _general(context),
                _Page.appearance => ThemeSettings(
                  appearance: widget.appearance,
                  systemAccent: widget.systemAccent,
                  onChange: widget.onChange,
                ),
                _Page.storage => const _LocalData(),
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _general(BuildContext context) {
    final value = widget.appearance;
    final apply = widget.onChange;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.quit != null) ...[
          LumaPanel(
            title: '窗口',
            child: LumaGroup(
              children: [
                LumaSwitchTile(
                  icon: Icons.minimize_rounded,
                  title: '退出时最小化',
                  subtitle: '点击关闭按钮时保留应用运行',
                  value: value.minimizeOnClose,
                  onChanged: (enabled) =>
                      apply(value.copyWith(minimizeOnClose: enabled)),
                ),
                if (value.minimizeOnClose) ...[
                  LumaTile(
                    icon: Icons.desktop_windows_outlined,
                    title: '最小化到',
                    trailing: LumaSelect<MinimizeTarget>(
                      key: const Key('minimize-target'),
                      value: value.minimizeTarget,
                      options: MinimizeTarget.values,
                      label: (target) =>
                          target == MinimizeTarget.tray ? '系统托盘' : '任务栏',
                      optionKey: (target) =>
                          ValueKey('minimize-${target.name}'),
                      width: 126,
                      onChanged: (target) =>
                          apply(value.copyWith(minimizeTarget: target)),
                    ),
                  ),
                  LumaTile(
                    icon: Icons.power_settings_new_rounded,
                    title: '退出应用',
                    onTap: widget.quit,
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: context.luma.gap),
        ],
        LumaPanel(
          title: '界面',
          child: LumaGroup(
            children: [
              LumaSwitchTile(
                icon: Icons.view_compact_outlined,
                title: '紧凑布局',
                value: value.compact,
                onChanged: (v) => apply(value.copyWith(compact: v)),
              ),
              LumaSwitchTile(
                icon: Icons.animation_rounded,
                title: '过渡动画',
                subtitle: '应用打开与关闭、页面切换和侧边栏收展',
                value: value.animate,
                onChanged: (v) => apply(value.copyWith(animate: v)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LocalData extends StatelessWidget {
  const _LocalData();

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    return LumaPanel(
      title: '管理本机数据',
      child: LumaGroup(
        children: [
          LumaTile(
            icon: Icons.history_rounded,
            title: '清除最近查询',
            subtitle: '保留关联账号和我的出装',
            onTap: () async {
              if (!await ask(context, '清除最近查询？', '这会移除本机保存的玩家查询记录。', '清除')) {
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
                '清理后需要联网才能再次查看资料。保留已保存的公告、关联账号、我的出装和偏好。',
                '清理',
              )) {
                return;
              }
              if (!context.mounted) return;
              final host = ScaffoldMessenger.of(context);
              try {
                await desk.clearCache();
                if (host.mounted) {
                  host.showSnackBar(const SnackBar(content: Text('本机缓存已清理')));
                }
              } on Exception {
                if (context.mounted) notifyUser(context, '无法清理缓存');
              }
            },
          ),
        ],
      ),
    );
  }
}
