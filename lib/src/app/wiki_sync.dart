import 'dart:convert';

import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/release.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/atlas_storage/wiki_edition.dart';
import 'package:luma/src/atlas_storage/wiki_shelf.dart';

typedef ReadWikiFile = Future<DocumentResponse> Function(
  PublicResource resource, {
  required int maxBytes,
  String? etag,
});

/// Keep sync metadata separate from temporary API responses. A failed check
/// never advances the clock, changes the validator or removes the last edition.
final class WikiSync {
  WikiSync(
    this.shelf,
    this._preferences,
    this._read,
    this._activate, {
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  static final source = PublicResource(
    Uri.https(
      'raw.githubusercontent.com',
      '/${Project.repository}/main/wiki/atlas.json',
    ),
    receiveTimeout: const Duration(seconds: 30),
  );
  static const _key = 'wiki.sync.v1';
  static const interval = Duration(hours: 6);
  final WikiShelf shelf;
  final PreferenceStore _preferences;
  final ReadWikiFile _read;
  final void Function(WikiBook) _activate;
  final DateTime Function() _now;
  Future<WikiCheck>? _running;
  bool _closed = false;

  Future<WikiCheck> check({bool manual = false}) =>
      _running ??= _check(manual).whenComplete(() => _running = null);

  Future<WikiCheck> _check(bool manual) async {
    try {
      final initial = shelf.current;
      await shelf.restore();
      if (_closed) return WikiCheck.unavailable;
      final current = shelf.current;
      if (current != null && current != initial) _activate(current);
      final previous = await _metadata(current?.digest);
      final age = previous == null ? null : _now().difference(previous.time);
      if (!manual && age != null && !age.isNegative && age < interval) {
        return WikiCheck.current;
      }
      if (_closed) return WikiCheck.unavailable;
      final file = await _read(
        source,
        maxBytes: WikiEdition.maxBytes,
        etag: previous?.etag,
      );
      if (_closed || !file.storable) return WikiCheck.unavailable;
      final text = file.body;
      if (text == null && previous?.etag == null) return WikiCheck.unavailable;
      final installed = text != null && await shelf.install(text);
      final active = shelf.current;
      if (_closed || active == null) return WikiCheck.unavailable;
      if (installed) _activate(active);

      // A preference write failure should only cause one extra download.
      try {
        await _preferences.write(
          _key,
          jsonEncode({
            'time': _now().toUtc().toIso8601String(),
            'etag': file.etag ?? (text == null ? previous?.etag : null),
            'digest': active.digest,
          }),
        );
      } on Exception {
        // The active SQLite file is already durable.
      }
      return installed ? WikiCheck.updated : WikiCheck.current;
    } on Exception {
      return WikiCheck.unavailable;
    }
  }

  Future<({DateTime time, String? etag})?> _metadata(String? digest) async {
    if (digest == null) return null;
    try {
      final raw = await _preferences.read(_key);
      if (raw == null) return null;
      final data = jsonDecode(raw);
      if (data
          case {
            'digest': final String saved,
            'time': final String time,
            'etag': final String? tag,
          }
          when saved == digest) {
        if (tag != null &&
            (tag.length > 256 || !RegExp(r'^(?:W/)?"[!-~]+"$').hasMatch(tag))) {
          return null;
        }
        return (time: DateTime.parse(time), etag: tag);
      }
    } on Exception {
      // A missing or damaged validator just means an unconditional request.
    }
    return null;
  }

  void dispose() {
    _closed = true;
    shelf.close();
  }
}
