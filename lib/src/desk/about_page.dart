import 'package:flutter/services.dart';
import 'package:luma/luma_ui.dart';
import 'package:material_ui/material_ui.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const version = appBuildName == null ? '开发版' : 'v$appBuildName';
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/brand/atlas-icon.png',
              width: 112,
              height: 112,
              excludeFromSemantics: true,
            ),
            const SizedBox(height: 20),
            Semantics(
              header: true,
              child: Text(
                '异锁图鉴',
                style: context.type.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              'Deadlock Atlas',
              style: context.type.titleMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            DecoratedBox(
              decoration: ShapeDecoration(
                color: colors.primary,
                shape: const StadiumBorder(),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 5,
                ),
                child: Text(
                  version,
                  key: const Key('about-version'),
                  style: context.type.labelLarge?.copyWith(
                    color: colors.onPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              '非官方玩家数据工具，数据来自 Deadlock API。',
              textAlign: TextAlign.center,
              style: context.type.bodyLarge?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
