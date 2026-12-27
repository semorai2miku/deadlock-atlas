import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/release.dart';
import 'package:luma/src/desk/external_link.dart';
import 'package:luma/src/desk/release_check.dart';
import 'package:luma/src/desk/widgets.dart';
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
    final compact = MediaQuery.sizeOf(context).height < 610;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          22,
          16,
          22 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/brand/atlas-icon.png',
              width: compact ? 84 : 110,
              height: compact ? 84 : 110,
              excludeFromSemantics: true,
            ),
            SizedBox(height: compact ? 10 : 18),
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
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.center,
              children: [
                _Badge(version, key: const Key('about-version')),
                _Badge(
                  'GPL-3.0',
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: context.l10n.appName,
                    applicationVersion: version,
                    applicationLegalese:
                        '© 2026 ${Project.author} · GPL-3.0-only',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              context.l10n.aboutText,
              textAlign: TextAlign.center,
              style: context.type.bodyLarge?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            const ReleaseCheck(),
            SizedBox(height: compact ? 20 : 32),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Divider(height: 1, color: context.luma.line),
            ),
            SizedBox(height: compact ? 12 : 18),
            const _Author(),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                TextButton.icon(
                  key: const Key('about-project'),
                  onPressed: () => openExternalLink(context, Project.source),
                  icon: const Icon(Icons.code_rounded, size: 19),
                  label: Text(context.l10n.aboutProject),
                ),
                TextButton.icon(
                  key: const Key('about-components'),
                  onPressed: () => openExternalLink(context, Project.ui),
                  icon: const Icon(Icons.layers_outlined, size: 19),
                  label: Text(context.l10n.aboutComponents),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, {this.onTap, super.key});
  final String text;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final interactive = onTap != null;
    final badge = Material(
      color: interactive ? context.luma.inset : context.colors.primary,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
          child: Text(
            text,
            style: context.type.labelLarge?.copyWith(
              color: interactive
                  ? context.colors.onSurfaceVariant
                  : context.colors.onPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
    return interactive
        ? Tooltip(message: context.l10n.licenses, child: badge)
        : badge;
  }
}

class _Author extends StatelessWidget {
  const _Author();

  Future<void> _copy(BuildContext context) async {
    try {
      await Clipboard.setData(const ClipboardData(text: Project.qq));
      if (context.mounted) notifyUser(context, context.l10n.copiedQQ);
    } on PlatformException {
      if (context.mounted) notifyUser(context, context.l10n.clipboardError);
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = context.colors.onSurfaceVariant;
    return Column(
      children: [
        Semantics(
          label: context.l10n.authorAccount(Project.author),
          excludeSemantics: true,
          child: Text(Project.author, style: context.type.titleMedium),
        ),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 7,
          children: [
            IconButton(
              key: const Key('about-github'),
              tooltip: context.l10n.authorProfile,
              onPressed: () => openExternalLink(context, Project.github),
              icon: FaIcon(FontAwesomeIcons.github, size: 22, color: color),
            ),
            IconButton(
              key: const Key('about-bilibili'),
              tooltip: context.l10n.authorVideo,
              onPressed: () => openExternalLink(context, Project.bilibili),
              icon: FaIcon(FontAwesomeIcons.bilibili, size: 22, color: color),
            ),
            Tooltip(
              message: context.l10n.copyQQ(Project.qq),
              child: TextButton.icon(
                key: const Key('about-qq'),
                onPressed: () => _copy(context),
                style: TextButton.styleFrom(foregroundColor: color),
                icon: const FaIcon(FontAwesomeIcons.qq, size: 19),
                label: const Text(Project.qq),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
