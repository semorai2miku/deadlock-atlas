import 'package:luma/luma_ui.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class ThemeSettings extends StatelessWidget {
  const ThemeSettings({
    required this.appearance,
    required this.systemAccent,
    required this.onChange,
    super.key,
  });

  final Appearance appearance;
  final int systemAccent;
  final ValueChanged<Appearance> onChange;

  @override
  Widget build(BuildContext context) {
    final gap = SizedBox(height: context.luma.gap);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LumaPanel(
          child: LumaTile(
            icon: Icons.contrast_rounded,
            title: context.l10n.themeMode,
            trailing: LumaSelect<AppearanceMode>(
              key: const Key('theme-mode'),
              value: appearance.mode,
              width: 128,
              options: AppearanceMode.values,
              label: (mode) => switch (mode) {
                AppearanceMode.system => context.l10n.system,
                AppearanceMode.light => context.l10n.light,
                AppearanceMode.dark => context.l10n.dark,
              },
              optionKey: (mode) => ValueKey('theme-mode-${mode.name}'),
              onChanged: (mode) => onChange(appearance.copyWith(mode: mode)),
            ),
          ),
        ),
        gap,
        Row(
          children: [
            const SizedBox(width: 6),
            Icon(
              Icons.palette_outlined,
              color: context.colors.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                context.l10n.themeColor,
                style: context.type.titleMedium,
              ),
            ),
            IconButton(
              tooltip: context.l10n.resetColor,
              color: context.colors.primary,
              onPressed: () =>
                  onChange(appearance.copyWith(tint: const Appearance().tint)),
              icon: const Icon(Icons.restart_alt_rounded),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LumaPanel(
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final tint in ThemeTint.values)
                if (tint != ThemeTint.custom || appearance.customColor != null)
                  _ColorChoice(
                    key: ValueKey('tint-${tint.name}'),
                    tint: tint,
                    color: Color(switch (tint) {
                      ThemeTint.automatic => systemAccent,
                      ThemeTint.custom => appearance.customColor!,
                      _ => tint.argb!,
                    }),
                    selected: appearance.tint == tint,
                    select: () => onChange(appearance.copyWith(tint: tint)),
                  ),
              IconButton.filledTonal(
                tooltip: context.l10n.customColor,
                onPressed: () async {
                  final initial =
                      appearance.customColor ??
                      appearance.themeColor(systemAccent);
                  final color = await pickLumaColor(context, Color(initial));
                  if (color != null && context.mounted) {
                    onChange(
                      appearance.copyWith(
                        tint: ThemeTint.custom,
                        customColor: color.toARGB32(),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ColorChoice extends StatelessWidget {
  const _ColorChoice({
    required this.tint,
    required this.color,
    required this.selected,
    required this.select,
    super.key,
  });

  final ThemeTint tint;
  final Color color;
  final bool selected;
  final VoidCallback select;

  String _label(BuildContext context) => switch (tint) {
    ThemeTint.automatic => context.l10n.systemAccent,
    ThemeTint.red => context.l10n.red,
    ThemeTint.blue => context.l10n.blue,
    ThemeTint.purple => context.l10n.purple,
    ThemeTint.pink => context.l10n.pink,
    ThemeTint.orange => context.l10n.orange,
    ThemeTint.yellow => context.l10n.yellow,
    ThemeTint.green => context.l10n.green,
    ThemeTint.gray => context.l10n.gray,
    ThemeTint.custom => context.l10n.savedColor,
  };

  @override
  Widget build(BuildContext context) {
    final light =
        ThemeData.estimateBrightnessForColor(color) == Brightness.light;
    return Semantics(
      selected: selected,
      button: true,
      child: Tooltip(
        message: _label(context),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: select,
          child: SizedBox.square(
            dimension: 52,
            child: Stack(
              alignment: Alignment.center,
              children: [
                AnimatedContainer(
                  duration: context.reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 140),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      width: 3,
                      color: selected
                          ? context.colors.primary
                          : Colors.transparent,
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    border: Border.all(color: context.luma.line),
                  ),
                  child: SizedBox.square(
                    dimension: 39,
                    child: selected
                        ? Icon(
                            Icons.check_rounded,
                            size: 21,
                            color: light ? Colors.black87 : Colors.white,
                          )
                        : null,
                  ),
                ),
                if (tint == ThemeTint.automatic)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: CircleAvatar(
                      radius: 10,
                      backgroundColor: context.colors.surfaceContainerHighest,
                      foregroundColor: context.colors.onSurface,
                      child: const Icon(Icons.colorize_rounded, size: 13),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
