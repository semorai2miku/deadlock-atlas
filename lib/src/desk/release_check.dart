import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:luma/foundation.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/release.dart';
import 'package:luma/src/desk/external_link.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class ReleaseCheck extends StatelessWidget {
  const ReleaseCheck({this.installed = appBuildName, super.key});
  final String? installed;

  @override
  Widget build(BuildContext context) => LumaTaskButton(
    key: const Key('about-check'),
    icon: Icons.refresh_rounded,
    label: context.l10n.checkRelease,
    busyLabel: context.l10n.checkingUpdates,
    task: () => _check(context),
    onError: (error, _) {
      if (!context.mounted ||
          AtlasScope.read(context).section != Section.about) {
        return;
      }
      final limited =
          error is ResourceFailure && error.kind == FailureKind.throttled;
      notifyUser(
        context,
        limited ? messageFor(context, error) : context.l10n.releaseLater,
      );
    },
  );

  Future<void> _check(BuildContext context) async {
    final desk = AtlasScope.read(context);
    final latest = await desk.checkRelease?.call();
    if (!context.mounted || desk.section != Section.about) return;
    if (latest == null) {
      notifyUser(context, context.l10n.releaseEmpty);
      return;
    }
    final current = ReleaseVersion.parse(installed ?? '');
    if (current != null && latest.version.compareTo(current) <= 0) {
      notifyUser(context, context.l10n.releaseCurrent);
      return;
    }
    unawaited(_offer(context, latest, current));
  }

  Future<void> _offer(
    BuildContext context,
    AppRelease latest,
    ReleaseVersion? current,
  ) async {
    final selected = await showDialog<Uri>(
      context: context,
      builder: (dialog) {
        final windows =
            !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
        final tag = 'v${latest.version}';
        return AlertDialog(
          scrollable: true,
          title: Text(
            current == null
                ? context.l10n.releaseLatest(tag)
                : context.l10n.releaseTitle(tag),
          ),
          content: current == null ? null : Text('v$current   →   $tag'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: Text(context.l10n.close),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, latest.page),
              child: Text(context.l10n.releasePage),
            ),
            if (windows && latest.files.contains(ReleaseFile.archive))
              OutlinedButton(
                onPressed: () =>
                    Navigator.pop(dialog, latest.download(ReleaseFile.archive)),
                child: Text(context.l10n.releaseArchive),
              ),
            if (windows && latest.files.contains(ReleaseFile.setup))
              FilledButton(
                onPressed: () =>
                    Navigator.pop(dialog, latest.download(ReleaseFile.setup)),
                child: Text(context.l10n.releaseInstaller),
              ),
          ],
        );
      },
    );
    if (context.mounted && selected != null) {
      await openExternalLink(context, selected);
    }
  }
}
