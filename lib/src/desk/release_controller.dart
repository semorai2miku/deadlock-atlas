import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/release.dart';

/// One startup request per app session. A manual check always takes priority.
final class ReleaseController {
  ReleaseController(this._preferences, this._check);

  static const ignoredKey = 'app.release.ignored.v1';
  final PreferenceStore _preferences;
  final Future<AppRelease?> Function()? _check;

  Future<AppRelease?>? _job;
  bool _started = false;
  bool _manual = false;

  bool get mayPrompt => !_manual;

  Future<AppRelease?> _load() =>
      _job ??= Future<AppRelease?>.sync(() => _check?.call())
          .whenComplete(() => _job = null);

  Future<AppRelease?> checkNow() {
    _manual = true;
    return _load();
  }

  Future<AppRelease?> onStart(ReleaseVersion current) async {
    if (_manual || _started) return null;
    _started = true;
    try {
      final release = await _load();
      if (_manual ||
          release == null ||
          release.version.compareTo(current) <= 0) {
        return null;
      }
      final ignored = await _preferences.read(ignoredKey);
      return _manual || ignored == release.version.toString() ? null : release;
    } on Exception {
      // Startup should remain silent when GitHub or local storage is unavailable.
      return null;
    }
  }

  Future<void> ignore(AppRelease release) =>
      _preferences.write(ignoredKey, release.version.toString());
}
