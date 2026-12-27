import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:luma/luma_ui.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/desk/motion.dart';
import 'package:luma/src/desk/navigation_editor.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/theme_settings.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

enum _Page {
  general,
  appearance,
  storage;

  String label(BuildContext context) => switch (this) {
    general => context.l10n.general,
    appearance => context.l10n.appearance,
    storage => context.l10n.localData,
  };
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
        PageHead(context.l10n.settings),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final page in _Page.values)
              ChoiceChip(
                key: ValueKey('settings-${page.name}'),
                showCheckmark: false,
                selected: _page == page,
                label: Text(page.label(context)),
                onSelected: (_) => setState(() => _page = page),
              ),
          ],
        ),
        SizedBox(height: gap),
        if (widget.issue)
          Text(
            context.l10n.settingsNotSaved,
            style: TextStyle(color: context.colors.error),
          ),
        Expanded(
          child: SectionTransition(
            selection: _page,
            child: SingleChildScrollView(
              key: PageStorageKey(_page),
              padding: EdgeInsets.only(
                bottom: gap + MediaQuery.paddingOf(context).bottom,
              ),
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
            title: context.l10n.window,
            child: LumaSwitchTile(
              icon: Icons.south_east_rounded,
              title: context.l10n.minimizeOnClose,
              value: value.minimizeOnClose,
              onChanged: (enabled) =>
                  apply(value.copyWith(minimizeOnClose: enabled)),
            ),
          ),
          SizedBox(height: context.luma.gap),
        ],
        LumaPanel(
          title: context.l10n.interfaceTitle,
          child: LumaGroup(
            children: [
              LumaTile(
                icon: Icons.language_rounded,
                title: context.l10n.language,
                trailing: LumaSelect<AppLanguage>(
                  key: const Key('app-language'),
                  value: value.language,
                  width: 144,
                  options: AppLanguage.values,
                  label: (language) => switch (language) {
                    AppLanguage.zh => '简体中文',
                    AppLanguage.en => 'English',
                  },
                  optionKey: (language) =>
                      ValueKey('language-${language.name}'),
                  onChanged: (language) =>
                      apply(value.copyWith(language: language)),
                ),
              ),
              if (defaultTargetPlatform == TargetPlatform.android ||
                  MediaQuery.sizeOf(context).width < 660)
                const NavigationSetting(),
              LumaSwitchTile(
                icon: Icons.view_compact_outlined,
                title: context.l10n.compactLayout,
                value: value.compact,
                onChanged: (v) => apply(value.copyWith(compact: v)),
              ),
              LumaSwitchTile(
                icon: Icons.animation_rounded,
                title: context.l10n.transitions,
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
        !await ask(
          context,
          context.l10n.clearCacheQuestion,
          context.l10n.clearCacheWarning,
          context.l10n.clear,
        ) ||
        !mounted) {
      return;
    }
    final desk = AtlasScope.read(context);
    final host = ScaffoldMessenger.of(context);
    setState(() => _clearing = true);
    try {
      await desk.clearCache();
      if (host.mounted && mounted) {
        host.showSnackBar(SnackBar(content: Text(context.l10n.cacheCleared)));
      }
    } on Exception {
      if (mounted) notifyUser(context, context.l10n.cannotClearCache);
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    return LumaPanel(
      title: context.l10n.manageData,
      child: LumaTile(
        icon: Icons.cleaning_services_outlined,
        title: context.l10n.clearCache,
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
