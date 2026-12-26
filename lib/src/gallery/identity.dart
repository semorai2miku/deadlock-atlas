import 'dart:math' as math;

import 'package:luma/luma_ui.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/gallery/palette.dart';
import 'package:material_ui/material_ui.dart';

void showGalleryAbout(BuildContext context, Color seed) => showAboutDialog(
  context: context,
  applicationName: 'Luma UI',
  applicationVersion: '0.1.0',
  applicationIcon: SizedBox.square(
    dimension: 40,
    child: CustomPaint(painter: LumaMarkPainter(seed)),
  ),
);

/// 启动图标和侧栏标记共用的两条折叠曲线。
class LumaMarkPainter extends CustomPainter {
  const LumaMarkPainter(this.color, {this.square = false});
  final Color color;
  final bool square;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 100, 100),
        Radius.circular(square ? 0 : 31),
      ),
      Paint()..color = color,
    );
    final upper = Path()
      ..moveTo(22, 58)
      ..cubicTo(36, 57, 38, 24, 52, 24)
      ..cubicTo(62, 24, 67, 40, 79, 37)
      ..cubicTo(72, 53, 59, 58, 48, 54)
      ..cubicTo(38, 51, 32, 62, 22, 58);
    canvas.drawPath(upper, Paint()..color = Colors.white);
    final lower = Path()
      ..moveTo(21, 66)
      ..cubicTo(41, 52, 52, 75, 78, 50)
      ..cubicTo(68, 74, 41, 88, 21, 66);
    canvas.drawPath(
      lower,
      Paint()..color = Colors.white.withValues(alpha: .68),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(LumaMarkPainter old) =>
      color != old.color || square != old.square;
}

class PaletteBanner extends StatelessWidget {
  const PaletteBanner({
    required this.appearance,
    required this.onChange,
    super.key,
  });

  final Appearance appearance;
  final ValueChanged<Appearance> onChange;

  @override
  Widget build(BuildContext context) {
    final theme = context.colors;
    final dark = theme.brightness == Brightness.dark;
    final background = Color.lerp(
      context.luma.panel,
      appearance.seed,
      dark ? .27 : .125,
    )!;
    final hex = appearance.seed
        .toARGB32()
        .toRadixString(16)
        .substring(2)
        .toUpperCase();
    return RepaintBoundary(
      child: Material(
        color: background,
        animationDuration: context.reduceMotion
            ? Duration.zero
            : LumaTheme.transition,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(context.luma.radius + 4),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _Contours(
                  dark ? theme.primary : appearance.seed,
                  dark,
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: context.luma.padding,
                vertical: context.luma.padding,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '主题色',
                    style: context.type.labelLarge?.copyWith(
                      color: theme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        appearance.accentName,
                        style: context.type.headlineSmall,
                      ),
                      Text(
                        '#$hex',
                        style: context.type.bodySmall?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                          letterSpacing: .45,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LumaSwatches<Accent>(
                    value: appearance.accent,
                    options: palette,
                    onChanged: (value) =>
                        onChange(appearance.copyWith(accent: value)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 只在颜色或画布尺寸变化时重绘。窄屏把图形收在色样右侧。
class _Contours extends CustomPainter {
  const _Contours(this.color, this.dark);
  final Color color;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    final height = size.height;
    final start = math.max(0.30 * width, math.min(width * .58, 285.0));
    final span = width - start;
    if (span < 62) return;
    final ink = Paint();
    final sun = Offset(start + span * .7, height * .30);
    canvas.drawCircle(
      sun,
      math.min(height * .175, span * .098),
      ink..color = Colors.white.withValues(alpha: dark ? .28 : .68),
    );

    for (var layer = 0; layer < 4; layer++) {
      final y = height * (.51 + layer * .135);
      final path = Path()
        ..moveTo(start, height)
        ..cubicTo(
          start + span * .20,
          y + height * .34,
          start + span * .24,
          y - height * .40,
          start + span * .56,
          y,
        )
        ..cubicTo(
          start + span * .80,
          y + height * .29,
          start + span * .85,
          height * (.06 + layer * .23),
          width,
          height * (.035 + layer * .21),
        )
        ..lineTo(width, height)
        ..close();
      ink.shader = LinearGradient(
        colors: [
          color.withValues(alpha: 0),
          color.withValues(alpha: (dark ? .22 : .24) + layer * .052),
        ],
      ).createShader(Rect.fromLTWH(start, 0, span, height));
      canvas.drawPath(path, ink);
      ink.shader = null;
    }
  }

  @override
  bool shouldRepaint(_Contours oldDelegate) =>
      color != oldDelegate.color || dark != oldDelegate.dark;
}
