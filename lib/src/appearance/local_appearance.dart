import 'dart:convert';

import 'package:luma/foundation.dart';
import 'package:luma/src/appearance/appearance.dart';

/// 每个字段单独容错。未知颜色或格式损坏不会阻止下次启动。
final class LocalAppearance implements AppearanceRepository {
  const LocalAppearance(this.store, {this.initialLanguage});
  final Future<AppLanguage?> Function()? initialLanguage;
  final PreferenceStore store;
  static const key = 'appearance.v1';

  @override
  Future<Appearance> load() async {
    final raw = await store.read(key);
    if (raw == null) {
      final language = await initialLanguage?.call();
      if (language == null) return const Appearance();
      final initial = Appearance(language: language);
      await save(initial);
      return initial;
    }
    try {
      final data = jsonDecode(raw);
      if (data is! Map<String, dynamic>) return const Appearance();
      final color = data['customColor'];
      final custom = color is int && color >= 0xFF000000 && color <= 0xFFFFFFFF
          ? color
          : null;
      final tint = ThemeTint.values.asNameMap()[data['tint']];
      return Appearance(
        language:
            AppLanguage.values.asNameMap()[data['language']] ?? AppLanguage.zh,
        accent: Accent.values.asNameMap()[data['accent']] ?? Accent.jade,
        mode:
            AppearanceMode.values.asNameMap()[data['mode']] ??
            const Appearance().mode,
        compact: data['compact'] == true,
        animate: data['animate'] != false,
        tint: tint == ThemeTint.custom && custom == null
            ? const Appearance().tint
            : tint ?? const Appearance().tint,
        customColor: custom,
        minimizeOnClose: data['minimizeOnClose'] != false,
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
      'language': value.language.name,
      'accent': value.accent.name,
      'mode': value.mode.name,
      'compact': value.compact,
      'animate': value.animate,
      'tint': value.tint.name,
      'customColor': ?value.customColor,
      'minimizeOnClose': value.minimizeOnClose,
      if (value.sidebarExpanded != null)
        'sidebarExpanded': value.sidebarExpanded,
    }),
  );
}
