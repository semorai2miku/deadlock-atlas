import 'package:luma/luma_ui.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/gallery/identity.dart';
import 'package:luma/src/gallery/palette.dart';
import 'package:luma/src/gallery/samples.dart';
import 'package:material_ui/material_ui.dart';

class AppearancePage extends StatelessWidget {
  const AppearancePage({
    required this.value,
    required this.onChange,
    super.key,
  });

  final Appearance value;
  final ValueChanged<Appearance> onChange;

  @override
  Widget build(BuildContext context) {
    final gap = SizedBox(height: context.luma.gap);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaletteBanner(appearance: value, onChange: onChange),
        gap,
        LumaColumns(
          first: AppearanceControls(value: value, onChange: onChange),
          second: Column(
            children: [
              LumaPanel(
                title: '明暗模式',
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final mode in modes.entries)
                      ChoiceChip(
                        avatar: Icon(mode.value.icon, size: 18),
                        label: Text(mode.value.label),
                        selected: value.mode == mode.key,
                        onSelected: (_) =>
                            onChange(value.copyWith(mode: mode.key)),
                      ),
                  ],
                ),
              ),
              gap,
              LumaPanel(
                title: '组件库',
                child: LumaGroup(
                  children: [
                    LumaTile(
                      icon: Icons.info_outline_rounded,
                      title: '关于 Luma UI',
                      onTap: () => showGalleryAbout(context, value.seed),
                    ),
                    LumaTile(
                      icon: Icons.description_outlined,
                      title: '开源许可',
                      onTap: () => showLicensePage(
                        context: context,
                        applicationName: 'Luma UI',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
