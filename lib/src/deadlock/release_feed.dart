import 'dart:convert';

import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/release.dart';

/// Only runs on a user-initiated check. Concurrent taps share the same job.
final class ReleaseFeed {
  ReleaseFeed(this._client, {this.redirect});
  final Future<Uri?> Function(PublicResource resource)? redirect;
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
      final locate = redirect;
      if (locate == null || (!error.isTemporary && error.status != 403)) {
        rethrow;
      }
      // Shared networks can exhaust GitHub's anonymous REST allowance. The
      // website publishes the current stable tag via a separate HTTP redirect.
      // Without asset metadata we offer the release page only.
      final page = await locate(
        PublicResource(
          Uri.parse('${Project.releases}/latest'),
          receiveTimeout: const Duration(seconds: 8),
        ),
      );
      if (page == Project.releases) return null;
      final release = page == null ? null : AppRelease.fromPage(page);
      if (release == null) rethrow;
      return release;
    } on FormatException {
      throw const ResourceFailure(FailureKind.invalid);
    }
  }
}
