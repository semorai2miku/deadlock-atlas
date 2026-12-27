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
    final latest = await desk.releases.checkNow();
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
    unawaited(_offerRelease(context, latest, current, automatic: false));
  }
}

/// Checks only after the first usable frame. A modal route, the tray, or a
/// manual check takes priority over automatic notifications.
class StartupRelease extends StatefulWidget {
  const StartupRelease({
    required this.installed,
    required this.child,
    super.key,
  });

  final String? installed;
  final Widget child;

  @override
  State<StartupRelease> createState() => _StartupReleaseState();
}

class _StartupReleaseState extends State<StartupRelease> {
  bool _started = false;
  AppRelease? _pending;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onResume: _schedule);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final desk = AtlasScope.of(context);
    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.windows ||
        !desk.ready ||
        widget.installed == null ||
        ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    if (!_started || _pending != null) _schedule();
  }

  void _schedule() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.windows) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_check());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _check() async {
    final desk = AtlasScope.read(context);
    final current = ReleaseVersion.parse(widget.installed ?? '');
    if (!desk.ready || current == null) return;
    if (!_started) {
      _started = true;
      _pending = await desk.releases.onStart(current);
    }
    final latest = _pending;
    if (!mounted ||
        latest == null ||
        !desk.releases.mayPrompt ||
        ModalRoute.of(context)?.isCurrent != true ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.hidden ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) {
      return;
    }
    _pending = null;
    await _offerRelease(context, latest, current, automatic: true);
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

Future<void> _offerRelease(
  BuildContext context,
  AppRelease latest,
  ReleaseVersion? current, {
  required bool automatic,
}) async {
  final desk = AtlasScope.read(context);
  final result = await showDialog<Object>(
    context: context,
    builder: (dialog) {
      final windows =
          !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
      final setup = windows && latest.files.contains(ReleaseFile.setup);
      final zip = windows && latest.files.contains(ReleaseFile.archive);
      final tag = 'v${latest.version}';
      final t = dialog.l10n;
      final highlights = latest.highlights(english: dialog.isEnglish);
      void select(Uri target) => Navigator.pop(dialog, target);
      return AlertDialog(
        key: const Key('release-notice'),
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
        contentPadding: const EdgeInsets.fromLTRB(24, 14, 24, 20),
        title: Row(
          children: [
            Icon(Icons.system_update_alt_rounded, color: dialog.colors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                current == null ? t.releaseLatest(tag) : t.releaseTitle(tag),
                style: dialog.type.titleLarge,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 422,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (current != null)
                Text(
                  'v$current   →   $tag',
                  style: dialog.type.labelLarge?.copyWith(
                    color: dialog.colors.onSurfaceVariant,
                  ),
                ),
              if (highlights.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final item in highlights)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '•  ',
                          style: TextStyle(color: dialog.colors.primary),
                        ),
                        Expanded(
                          child: Text(
                            item,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              if (setup || !automatic)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    onPressed: () => select(latest.page),
                    label: Text(t.releasePage),
                  ),
                ),
              const SizedBox(height: 10),
              const Divider(),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 6,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (automatic)
                    TextButton(
                      key: const Key('ignore-release'),
                      onPressed: () => Navigator.pop(dialog, _Decision.ignore),
                      child: Text(t.ignoreRelease),
                    ),
                  TextButton(
                    key: const Key('release-later'),
                    onPressed: () => Navigator.pop(dialog),
                    child: Text(automatic ? t.remindLater : t.close),
                  ),
                  if (zip && !automatic)
                    OutlinedButton(
                      onPressed: () =>
                          select(latest.download(ReleaseFile.archive)),
                      child: Text(t.releaseArchive),
                    ),
                  if (setup || automatic)
                    FilledButton.icon(
                      key: const Key('release-update'),
                      onPressed: () => select(
                        setup
                            ? latest.download(ReleaseFile.setup)
                            : latest.page,
                      ),
                      icon: Icon(
                        setup
                            ? Icons.download_rounded
                            : Icons.open_in_new_rounded,
                        size: 18,
                      ),
                      label: Text(automatic ? t.updateNow : t.releaseInstaller),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
  if (result == _Decision.ignore) {
    try {
      await desk.releases.ignore(latest);
    } on Exception {
      if (context.mounted) notifyUser(context, context.l10n.saveError);
    }
  } else if (result is Uri && context.mounted) {
    await openExternalLink(context, result);
  }
}

enum _Decision { ignore }
