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

bool get _supportsUpdates =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.android);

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
    if (!_supportsUpdates ||
        !desk.ready ||
        widget.installed == null ||
        ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    if (!_started || _pending != null) _schedule();
  }

  void _schedule() {
    if (!_supportsUpdates) return;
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
      final android =
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android &&
          latest.files.contains(ReleaseFile.android);
      final inPlace =
          windows &&
          desk.setupTransfer != null &&
          (setup || latest.files.isEmpty);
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
              if (setup || android || inPlace || !automatic)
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
                  if (setup || android || inPlace || automatic)
                    FilledButton.icon(
                      key: const Key('release-update'),
                      onPressed: () {
                        if (inPlace) {
                          Navigator.pop(dialog, _Decision.install);
                        } else if (android) {
                          select(latest.download(ReleaseFile.android));
                        } else if (setup) {
                          select(latest.download(ReleaseFile.setup));
                        } else {
                          select(latest.page);
                        }
                      },
                      icon: Icon(
                        setup || android || inPlace
                            ? Icons.download_rounded
                            : Icons.open_in_new_rounded,
                        size: 18,
                      ),
                      label: Text(
                        !automatic && android ? t.downloadApk : t.updateNow,
                      ),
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
  } else if (result == _Decision.install && context.mounted) {
    final page = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SetupDialog(latest, desk.setupTransfer!),
    );
    if (page == true && context.mounted) {
      await openExternalLink(context, latest.page);
    }
  } else if (result is Uri && context.mounted) {
    await openExternalLink(context, result);
  }
}

enum _Decision { ignore, install }

class _SetupDialog extends StatefulWidget {
  const _SetupDialog(this.release, this.create);
  final AppRelease release;
  final SetupTransfer Function() create;

  @override
  State<_SetupDialog> createState() => _SetupDialogState();
}

class _SetupDialogState extends State<_SetupDialog> {
  SetupTransfer? _active;
  double? _progress;
  SetupFailure? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_install());
  }

  Future<void> _install() async {
    if (_active != null) return;
    final job = widget.create();
    setState(() {
      _active = job;
      _error = null;
      _progress = null;
    });
    try {
      await job.install(widget.release, (fraction) {
        if (mounted && identical(job, _active) && fraction != _progress) {
          setState(() => _progress = fraction);
        }
      });
      if (!mounted || !identical(job, _active)) return;
      _active = null;
      Navigator.pop(context);
    } on SetupFailure catch (error) {
      if (!mounted || !identical(job, _active)) return;
      setState(() {
        _error = error;
        _active = null;
      });
    }
  }

  @override
  void dispose() {
    _active?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final verifying = _progress == 1 && _error == null;
    return PopScope(
      canPop: !verifying,
      child: AlertDialog(
        key: const Key('setup-progress'),
        title: Text(switch (_error) {
          SetupFailure.invalid => t.verifySetupError,
          SetupFailure.launch => t.launchSetupError,
          null => verifying ? t.verifyingSetup : t.downloadingSetup,
          _ => t.downloadSetupError,
        }),
        content: _error == null
            ? SizedBox(
                width: 320,
                child: LinearProgressIndicator(value: _progress),
              )
            : null,
        actions: [
          if (_error != null)
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(t.releasePage),
            ),
          TextButton(
            onPressed: verifying
                ? null
                : () {
                    _active?.cancel();
                    _active = null;
                    Navigator.pop(context);
                  },
            child: Text(t.cancel),
          ),
          if (_error != null)
            FilledButton(onPressed: _install, child: Text(t.retry)),
        ],
      ),
    );
  }
}
