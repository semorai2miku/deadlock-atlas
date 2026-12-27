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
    required this.supportsTray,
    super.key,
  });

  final Appearance appearance;
  final ValueChanged<Appearance> onChange;
  final bool issue;
  final int systemAccent;
  final bool supportsTray;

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
                _Page.storage => _LocalData(
                  key: ValueKey(AtlasScope.of(context).revision),
                ),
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
        if (widget.supportsTray) ...[
          LumaPanel(
            title: '窗口',
            child: LumaSwitchTile(
              icon: Icons.south_east_rounded,
              title: '退出时最小化',
              value: value.minimizeOnClose,
              onChanged: (enabled) =>
                  apply(value.copyWith(minimizeOnClose: enabled)),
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

class _LocalData extends StatefulWidget {
  const _LocalData({super.key});
  @override
  State<_LocalData> createState() => _LocalDataState();
}

class _LocalDataState extends State<_LocalData> {
  late final _usage = AtlasScope.read(context).api.cache.watchBodyBytes();
  bool _clearing = false;

  String _bytes(int count) {
    if (count < 1024) return '$count B';
    if (count < 1024 * 1024) return '${(count / 1024).toStringAsFixed(1)} KB';
    return '${(count / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Future<void> _clear() async {
    if (_clearing ||
        !await ask(context, '清除缓存？', '同时清除最近查询。关联账号、收藏出装、公告和设置会保留。', '清除') ||
        !mounted) {
      return;
    }
    final desk = AtlasScope.read(context);
    final host = ScaffoldMessenger.of(context);
    setState(() => _clearing = true);
    try {
      await desk.clearCache();
      if (host.mounted) {
        host.showSnackBar(const SnackBar(content: Text('缓存已清除')));
      }
    } on Exception {
      if (mounted) notifyUser(context, '无法清除缓存');
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    return LumaPanel(
      title: '管理本机数据',
      child: LumaTile(
        icon: Icons.cleaning_services_outlined,
        title: '清除缓存',
        onTap: _clearing ? null : _clear,
        trailing: StreamBuilder<int>(
          stream: _usage,
          builder: (context, snapshot) {
            final value = snapshot.data;
            return Text(
              value != null
                  ? _bytes(value + desk.library.recentBytes)
                  : snapshot.hasError
                  ? '—'
                  : '…',
              key: const Key('cache-size'),
              style: context.type.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            );
          },
        ),
      ),
    );
  }
}
