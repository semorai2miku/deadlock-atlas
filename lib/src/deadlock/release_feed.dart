import 'dart:convert';

import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/release.dart';

/// Only runs on a user-initiated check. Concurrent taps share the same job.
final class ReleaseFeed {
  ReleaseFeed(this._client);
  final DocumentClient _client;
  static final _latest = PublicResource(
    Uri.https('api.github.com', '/repos/${Project.repository}/releases/latest'),
    receiveTimeout: const Duration(seconds: 12),
  );
  Future<AppRelease?>? _job;
  Future<AppRelease?> check() =>
      _job ??= _read().whenComplete(() => _job = null);

  Future<AppRelease?> _read() async {
    try {
      final response = await _client.fetch(_latest);
      final raw = response.body;
      if (raw == null) throw const FormatException();
      return AppRelease.fromJson(jsonDecode(raw));
    } on ResourceFailure catch (error) {
      if (error.status == 404) return null;
      rethrow;
    } on FormatException {
      throw const ResourceFailure(FailureKind.invalid);
    }
  }
}
