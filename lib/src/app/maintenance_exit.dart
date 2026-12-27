import 'package:luma/src/desk/state.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// Setup asks for a real exit, independently of the user's close-to-tray setting.
class MaintenanceExit {
  final navigator = GlobalKey<NavigatorState>();
  DialogRoute<bool>? _prompt;
  int? _request;

  void withdraw(int request) {
    if (_request != request) return;
    _request = null;
    final route = _prompt;
    _prompt = null;
    if (route != null && route.isActive) {
      route.navigator?.removeRoute(route, false);
    }
  }

  Future<bool> prepare(
    int request, {
    required Future<void> preferences,
    required AtlasState desk,
    required Future<void> Function() restore,
  }) async {
    if (_request != null) return false;
    _request = request;
    try {
      await preferences;
      final safety = await desk.prepareExit();
      if (_request != request || safety == ExitSafety.busy) return false;
      if (safety == ExitSafety.ready) return true;
      await restore();
      final host = navigator.currentState;
      if (_request != request || host == null || !host.mounted) return false;
      final prompt = _prompt = DialogRoute<bool>(
        context: host.context,
        builder: (ctx) {
          final t = ctx.l10n;
          return AlertDialog(
            title: Text(t.maintenanceExit),
            content: Text(t.unsavedExit),
            actions: [
              TextButton(
                autofocus: true,
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(t.continueEditing),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(t.discardExit),
              ),
            ],
          );
        },
      );
      final discard = await host.push(prompt);
      return discard == true &&
          _request == request &&
          await desk.prepareExit() != ExitSafety.busy;
    } finally {
      if (_request == request) {
        _request = null;
        _prompt = null;
      }
    }
  }
}
