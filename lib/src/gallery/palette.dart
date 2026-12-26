import 'package:luma/src/appearance/appearance.dart';
import 'package:material_ui/material_ui.dart';

typedef SwatchOption = ({Color color, String label});

const palette = <Accent, SwatchOption>{
  Accent.jade: (color: Color(0xFF00796B), label: '青屿'),
  Accent.blue: (color: Color(0xFF3772C4), label: '晴川'),
  Accent.violet: (color: Color(0xFF7857BD), label: '紫藤'),
  Accent.rose: (color: Color(0xFFB64D71), label: '蔷薇'),
  Accent.amber: (color: Color(0xFFAC5A1B), label: '琥珀'),
};

const modes = {
  AppearanceMode.system: (icon: Icons.brightness_auto_outlined, label: '跟随系统'),
  AppearanceMode.light: (icon: Icons.light_mode_outlined, label: '浅色'),
  AppearanceMode.dark: (icon: Icons.dark_mode_outlined, label: '深色'),
};

extension AppearancePresentation on Appearance {
  ThemeMode get themeMode => switch (mode) {
    AppearanceMode.system => ThemeMode.system,
    AppearanceMode.light => ThemeMode.light,
    AppearanceMode.dark => ThemeMode.dark,
  };

  Color get seed => palette[accent]!.color;
  String get accentName => palette[accent]!.label;
}
