import 'package:flutter/services.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final version = appBuildName == null
        ? context.l10n.devBuild
        : 'v$appBuildName';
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
                context.l10n.shortName,
                style: context.type.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (!context.isEnglish)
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
              context.l10n.aboutText,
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
