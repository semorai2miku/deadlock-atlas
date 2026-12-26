/// 纯 Dart 偏好。使用稳定键而非枚举下标，允许后续调整显示顺序。
enum Accent { jade, blue, violet, rose, amber }

enum AppearanceMode { system, light, dark }

final class Appearance {
  const Appearance({
    this.accent = Accent.jade,
    this.mode = AppearanceMode.system,
    this.compact = false,
    this.animate = true,
  });

  final Accent accent;
  final AppearanceMode mode;
  final bool compact;
  final bool animate;

  Appearance copyWith({
    Accent? accent,
    AppearanceMode? mode,
    bool? compact,
    bool? animate,
  }) => Appearance(
    accent: accent ?? this.accent,
    mode: mode ?? this.mode,
    compact: compact ?? this.compact,
    animate: animate ?? this.animate,
  );
}

abstract interface class AppearanceRepository {
  Future<Appearance> load();
  Future<void> save(Appearance value);
}
