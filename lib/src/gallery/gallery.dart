import 'package:luma/luma_ui.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/gallery/appearance_page.dart';
import 'package:luma/src/gallery/controls_page.dart';
import 'package:luma/src/gallery/identity.dart';
import 'package:luma/src/gallery/overview.dart';
import 'package:luma/src/gallery/palette.dart';
import 'package:material_ui/material_ui.dart';

class Gallery extends StatefulWidget {
  const Gallery({
    required this.value,
    required this.onChange,
    this.warning,
    super.key,
  });

  final Appearance value;
  final ValueChanged<Appearance> onChange;
  final ({String message, VoidCallback retry})? warning;

  @override
  State<Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<Gallery> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    final onChange = widget.onChange;
    final pages = <({LumaDestination destination, WidgetBuilder build})>[
      (
        destination: const LumaDestination(
          label: '总览',
          title: '组件总览',
          icon: Icons.dashboard_outlined,
          activeIcon: Icons.dashboard_rounded,
        ),
        build: (_) => Overview(value: value, onChange: onChange),
      ),
      (
        destination: const LumaDestination(
          label: '控件',
          title: '输入控件',
          icon: Icons.tune_outlined,
          activeIcon: Icons.tune_rounded,
        ),
        build: (_) => const ControlsPage(),
      ),
      (
        destination: const LumaDestination(
          label: '反馈',
          title: '交互反馈',
          icon: Icons.forum_outlined,
          activeIcon: Icons.forum_rounded,
        ),
        build: (_) => const FeedbackPage(),
      ),
      (
        destination: const LumaDestination(
          label: '外观',
          title: '外观设置',
          icon: Icons.palette_outlined,
          activeIcon: Icons.palette_rounded,
        ),
        build: (_) => AppearancePage(value: value, onChange: onChange),
      ),
    ];
    return LumaShell(
      destinations: [for (final page in pages) page.destination],
      index: _index,
      onSelect: (newIndex) {
        if (newIndex == _index) return;
        FocusManager.instance.primaryFocus?.unfocus();
        setState(() => _index = newIndex);
      },
      brand: 'Luma UI',
      mark: CustomPaint(painter: LumaMarkPainter(value.seed)),
      actions: _ModeChoice(
        mode: value.mode,
        onChanged: (mode) => onChange(value.copyWith(mode: mode)),
      ),
      footer: TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: context.colors.onSurfaceVariant,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
        onPressed: () => showGalleryAbout(context, value.seed),
        icon: const Icon(Icons.info_outline_rounded, size: 20),
        label: const Text('关于组件库'),
      ),
      body: LumaPageStack(
        index: _index,
        builders: [
          for (final page in pages)
            (context) => SingleChildScrollView(
              key: PageStorageKey(page.destination.title),
              primary: false,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.only(bottom: 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.warning case final warning?) ...[
                    LumaTile(
                      icon: Icons.warning_amber_rounded,
                      title: warning.message,
                      color: context.colors.error,
                      trailing: TextButton(
                        onPressed: warning.retry,
                        child: const Text('重试'),
                      ),
                    ),
                    SizedBox(height: context.luma.gap),
                  ],
                  page.build(context),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ModeChoice extends StatelessWidget {
  const _ModeChoice({required this.mode, required this.onChanged});

  final AppearanceMode mode;
  final ValueChanged<AppearanceMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final available = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(20) / 20;
    if (available < 220 + 100 * textScale) {
      return PopupMenuButton<AppearanceMode>(
        tooltip: '明暗模式',
        icon: Icon(modes[mode]!.icon),
        initialValue: mode,
        onSelected: onChanged,
        itemBuilder: (_) => [
          for (final entry in modes.entries)
            PopupMenuItem(value: entry.key, child: Text(entry.value.label)),
        ],
      );
    }
    return LumaIconChoice(value: mode, options: modes, onChanged: onChanged);
  }
}
