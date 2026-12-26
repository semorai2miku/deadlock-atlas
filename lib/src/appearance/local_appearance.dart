import 'dart:convert';

import 'package:luma/foundation.dart';
import 'package:luma/src/appearance/appearance.dart';

/// 每个字段单独容错。未知颜色或格式损坏不会阻止下次启动。
final class LocalAppearance implements AppearanceRepository {
  const LocalAppearance(this.store);
  final PreferenceStore store;
  static const key = 'appearance.v1';

  @override
  Future<Appearance> load() async {
    final raw = await store.read(key);
    if (raw == null) return const Appearance();
    try {
      final data = jsonDecode(raw);
      if (data is! Map<String, dynamic>) return const Appearance();
      final color = data['customColor'];
      final custom = color is int && color >= 0xFF000000 && color <= 0xFFFFFFFF
          ? color
          : null;
      final tint = ThemeTint.values.asNameMap()[data['tint']];
      return Appearance(
        accent: Accent.values.asNameMap()[data['accent']] ?? Accent.jade,
        mode:
            AppearanceMode.values.asNameMap()[data['mode']] ??
            AppearanceMode.system,
        compact: data['compact'] == true,
        animate: data['animate'] != false,
        tint: tint == ThemeTint.custom && custom == null
            ? ThemeTint.automatic
            : tint ?? ThemeTint.automatic,
        customColor: custom,
        paletteStyle:
            PaletteStyle.values.asNameMap()[data['paletteStyle']] ??
            PaletteStyle.vivid,
        minimizeOnClose: data['minimizeOnClose'] == true,
        minimizeTarget:
            MinimizeTarget.values.asNameMap()[data['minimizeTarget']] ??
            MinimizeTarget.taskbar,
        sidebarExpanded: data['sidebarExpanded'] is bool
            ? data['sidebarExpanded'] as bool
            : null,
      );
    } on FormatException {
      return const Appearance();
    }
  }

  @override
  Future<void> save(Appearance value) => store.write(
    key,
    jsonEncode({
      'accent': value.accent.name,
      'mode': value.mode.name,
      'compact': value.compact,
      'animate': value.animate,
      'tint': value.tint.name,
      'customColor': ?value.customColor,
      'paletteStyle': value.paletteStyle.name,
      'minimizeOnClose': value.minimizeOnClose,
      'minimizeTarget': value.minimizeTarget.name,
      if (value.sidebarExpanded != null)
        'sidebarExpanded': value.sidebarExpanded,
    }),
  );
}
