import 'package:luma/src/l10n/language.dart';

export 'package:luma/src/l10n/language.dart' show AppLanguage;

/// 纯 Dart 偏好。使用稳定键而非枚举下标，允许后续调整显示顺序。
enum Accent { jade, blue, violet, rose, amber }

enum AppearanceMode { system, light, dark }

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
    this.language = AppLanguage.zh,
    this.accent = Accent.jade,
    this.mode = AppearanceMode.system,
    this.compact = false,
    this.animate = true,
    this.sidebarExpanded,
    this.tint = ThemeTint.automatic,
    this.customColor,
    this.minimizeOnClose = true,
  });

  final AppLanguage language;
  final Accent accent;
  final AppearanceMode mode;
  final bool compact;
  final bool animate;
  final ThemeTint tint;
  final int? customColor;
  final bool minimizeOnClose;

  static const fallbackColor = 0xFF186BD5;
  int themeColor(int systemAccent) => switch (tint) {
    ThemeTint.automatic => systemAccent,
    ThemeTint.custom => customColor ?? fallbackColor,
    _ => tint.argb!,
  };

  /// 未手动选择时按窗口宽度自动折叠。
  final bool? sidebarExpanded;

  Appearance copyWith({
    AppLanguage? language,
    Accent? accent,
    AppearanceMode? mode,
    bool? compact,
    bool? animate,
    bool? sidebarExpanded,
    ThemeTint? tint,
    int? customColor,
    bool? minimizeOnClose,
  }) => Appearance(
    language: language ?? this.language,
    accent: accent ?? this.accent,
    mode: mode ?? this.mode,
    compact: compact ?? this.compact,
    animate: animate ?? this.animate,
    sidebarExpanded: sidebarExpanded ?? this.sidebarExpanded,
    tint: tint ?? this.tint,
    customColor: customColor ?? this.customColor,
    minimizeOnClose: minimizeOnClose ?? this.minimizeOnClose,
  );
}

abstract interface class AppearanceRepository {
  Future<Appearance> load();
  Future<void> save(Appearance value);
}
