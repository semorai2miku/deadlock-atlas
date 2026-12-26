/// 纯 Dart 偏好。使用稳定键而非枚举下标，允许后续调整显示顺序。
enum Accent { jade, blue, violet, rose, amber }

enum AppearanceMode { system, light, dark }

enum MinimizeTarget { taskbar, tray }

enum PaletteStyle { vivid, balanced, soft, monochrome }

/// 使用不透明 ARGB 值，共享偏好层无需依赖 Flutter。
enum ThemeTint {
  automatic,
  red(0xFFF14B48),
  blue(0xFF1684EF),
  purple(0xFFB636DD),
  pink(0xFFF52D60),
  orange(0xFFFA8C25),
  yellow(0xFFFFC400),
  green(0xFF2DBF62),
  gray(0xFF909198),
  custom;

  const ThemeTint([this.argb]);
  final int? argb;
}

final class Appearance {
  const Appearance({
    this.accent = Accent.jade,
    this.mode = AppearanceMode.system,
    this.compact = false,
    this.animate = true,
    this.sidebarExpanded,
    this.tint = ThemeTint.automatic,
    this.customColor,
    this.paletteStyle = PaletteStyle.vivid,
    this.minimizeOnClose = false,
    this.minimizeTarget = MinimizeTarget.taskbar,
  });

  final Accent accent;
  final AppearanceMode mode;
  final bool compact;
  final bool animate;
  final ThemeTint tint;
  final int? customColor;
  final PaletteStyle paletteStyle;
  final bool minimizeOnClose;
  final MinimizeTarget minimizeTarget;

  static const fallbackColor = 0xFF186BD5;
  int themeColor(int systemAccent) => switch (tint) {
    ThemeTint.automatic => systemAccent,
    ThemeTint.custom => customColor ?? fallbackColor,
    _ => tint.argb!,
  };

  /// 未手动选择时按窗口宽度自动折叠。
  final bool? sidebarExpanded;

  Appearance copyWith({
    Accent? accent,
    AppearanceMode? mode,
    bool? compact,
    bool? animate,
    bool? sidebarExpanded,
    ThemeTint? tint,
    int? customColor,
    PaletteStyle? paletteStyle,
    bool? minimizeOnClose,
    MinimizeTarget? minimizeTarget,
  }) => Appearance(
    accent: accent ?? this.accent,
    mode: mode ?? this.mode,
    compact: compact ?? this.compact,
    animate: animate ?? this.animate,
    sidebarExpanded: sidebarExpanded ?? this.sidebarExpanded,
    tint: tint ?? this.tint,
    customColor: customColor ?? this.customColor,
    paletteStyle: paletteStyle ?? this.paletteStyle,
    minimizeOnClose: minimizeOnClose ?? this.minimizeOnClose,
    minimizeTarget: minimizeTarget ?? this.minimizeTarget,
  );
}

abstract interface class AppearanceRepository {
  Future<Appearance> load();
  Future<void> save(Appearance value);
}
