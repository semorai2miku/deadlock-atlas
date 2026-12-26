import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

enum LumaDensity { comfortable, compact }

/// Material 语义之外的少数共享值。颜色随种子色、亮度一起过渡。
@immutable
final class LumaTokens extends ThemeExtension<LumaTokens> {
  const LumaTokens({
    required this.canvas,
    required this.panel,
    required this.inset,
    required this.selection,
    required this.line,
    required this.gap,
    required this.padding,
    required this.radius,
  });

  final Color canvas;
  final Color panel;
  final Color inset;
  final Color selection;
  final Color line;
  final double gap;
  final double padding;
  final double radius;

  @override
  LumaTokens copyWith({
    Color? canvas,
    Color? panel,
    Color? inset,
    Color? selection,
    Color? line,
    double? gap,
    double? padding,
    double? radius,
  }) => LumaTokens(
    canvas: canvas ?? this.canvas,
    panel: panel ?? this.panel,
    inset: inset ?? this.inset,
    selection: selection ?? this.selection,
    line: line ?? this.line,
    gap: gap ?? this.gap,
    padding: padding ?? this.padding,
    radius: radius ?? this.radius,
  );

  @override
  LumaTokens lerp(LumaTokens? other, double t) {
    if (other == null) return this;
    return LumaTokens(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      panel: Color.lerp(panel, other.panel, t)!,
      inset: Color.lerp(inset, other.inset, t)!,
      selection: Color.lerp(selection, other.selection, t)!,
      line: Color.lerp(line, other.line, t)!,
      gap: lerpDouble(gap, other.gap, t)!,
      padding: lerpDouble(padding, other.padding, t)!,
      radius: lerpDouble(radius, other.radius, t)!,
    );
  }
}

/// 密度只改变间距和圆角。切换密度时无需为窗口内所有 Material 控件插值整套主题。
class LumaDensityScope extends StatelessWidget {
  const LumaDensityScope({
    required this.compact,
    required this.child,
    this.animate = false,
    super.key,
  });
  final bool compact;
  final bool animate;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).extension<LumaTokens>()!;
    final amount = compact ? 1.0 : 0.0;
    final target = base.copyWith(gap: 12, padding: 16, radius: 16);
    if (!animate) {
      return _Metrics(data: compact ? target : base, child: child);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(end: amount),
      duration: context.reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 215),
      curve: Curves.easeOutCubic,
      builder: (_, t, child) =>
          _Metrics(data: base.lerp(target, t), child: child!),
      child: child,
    );
  }
}

class _Metrics extends InheritedWidget {
  const _Metrics({required this.data, required super.child});
  final LumaTokens data;

  @override
  bool updateShouldNotify(_Metrics oldWidget) =>
      data.gap != oldWidget.data.gap ||
      data.radius != oldWidget.data.radius ||
      data.panel != oldWidget.data.panel ||
      data.canvas != oldWidget.data.canvas ||
      data.selection != oldWidget.data.selection ||
      data.inset != oldWidget.data.inset ||
      data.line != oldWidget.data.line ||
      data.padding != oldWidget.data.padding;
}

extension LumaContext on BuildContext {
  LumaTokens get luma =>
      dependOnInheritedWidgetOfExactType<_Metrics>()?.data ??
      Theme.of(this).extension<LumaTokens>()!;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get type => Theme.of(this).textTheme;
  bool get reduceMotion => MediaQuery.disableAnimationsOf(this);
}

/// 组件只引用当前主题的语义值。宿主可选择任意种子色。
abstract final class LumaTheme {
  static const defaultSeed = Color(0xFF00796B);
  static const transition = Duration(milliseconds: 220);

  static ThemeData build({
    Color seed = defaultSeed,
    Brightness brightness = Brightness.light,
    LumaDensity density = LumaDensity.comfortable,
    DynamicSchemeVariant variant = DynamicSchemeVariant.tonalSpot,
  }) {
    final dark = brightness == Brightness.dark;
    final compact = density == LumaDensity.compact;
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      dynamicSchemeVariant: variant,
    );
    final tintSeed = variant == DynamicSchemeVariant.monochrome
        ? scheme.primary
        : seed;
    final neutral = dark ? const Color(0xFF131719) : Colors.white;
    Color tint(Color color, double amount) =>
        Color.lerp(neutral, color, amount)!;

    final panel = dark ? tint(scheme.primary, .065) : neutral;
    final tokens = LumaTokens(
      canvas: dark
          ? neutral
          : Color.lerp(const Color(0xFFF6F7F8), tintSeed, .018)!,
      panel: panel,
      inset: dark ? tint(scheme.primary, .12) : tint(scheme.primary, .055),
      selection: dark ? tint(scheme.primary, .22) : tint(tintSeed, .14),
      line: Color.lerp(panel, scheme.onSurface, dark ? .13 : .092)!,
      gap: compact ? 12 : 18,
      padding: compact ? 16 : 22,
      radius: compact ? 16 : 22,
    );
    final colors = scheme.copyWith(
      surface: panel,
      onSurface: dark
          ? scheme.onSurface
          : Color.lerp(const Color(0xFF1A2527), tintSeed, .09)!,
      surfaceContainerLow: tokens.canvas,
      surfaceContainerHighest: tokens.inset,
      outlineVariant: tokens.line,
    );
    final windows = defaultTargetPlatform == TargetPlatform.windows;
    final base = ThemeData(
      colorScheme: colors,
      fontFamily: windows ? 'Segoe UI' : null,
      fontFamilyFallback: windows
          ? const ['Microsoft YaHei UI', 'Microsoft YaHei']
          : null,
    );
    final text = base.textTheme;
    final rounded = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    final button = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(64, 46)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      ),
      textStyle: WidgetStatePropertyAll(
        text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
      shape: WidgetStatePropertyAll(rounded),
    );
    return base.copyWith(
      scaffoldBackgroundColor: tokens.canvas,
      extensions: [tokens],
      // 滑块两端与窗口边缘留出空隙，避免被系统圆角裁掉。
      scrollbarTheme: const ScrollbarThemeData(
        mainAxisMargin: 8,
        crossAxisMargin: 3,
        radius: Radius.circular(8),
      ),
      dividerTheme: DividerThemeData(
        space: 1,
        thickness: 1,
        color: tokens.line,
      ),
      textTheme: text.copyWith(
        headlineSmall: text.headlineSmall?.copyWith(
          fontFamily: windows ? 'Segoe UI Variable Display' : null,
          fontSize: 25,
          height: 1.25,
          fontWeight: FontWeight.w700,
        ),
        titleLarge: text.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
        titleMedium: text.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
          fontSize: 16,
        ),
        titleSmall: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        bodyLarge: text.bodyLarge?.copyWith(fontSize: 15, height: 1.5),
        bodyMedium: text.bodyMedium?.copyWith(height: 1.55),
        bodySmall: text.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
          height: 1.5,
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: tokens.inset,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.primary, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(style: button),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: button.copyWith(
          side: WidgetStatePropertyAll(
            BorderSide(color: colors.outline.withValues(alpha: .55)),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: panel,
        indicatorColor: tokens.selection,
        elevation: 0,
        labelTextStyle: WidgetStatePropertyAll(text.labelMedium),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: rounded,
        elevation: 1,
      ),
    );
  }
}
