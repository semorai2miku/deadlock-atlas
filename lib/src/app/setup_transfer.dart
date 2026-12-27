import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:luma/src/atlas/release.dart';

typedef StartSetup = Future<bool> Function(
  File path,
  Uri origin,
  String sha256,
);

/// Each download owns its HTTP client. Closing it never cancels a match query.
final class WindowsSetupTransfer implements SetupTransfer {
  WindowsSetupTransfer(this._start, {http.Client? client, Directory? temporary})
    : _client = client ?? http.Client(),
      _temp = temporary ?? Directory.systemTemp;

  final StartSetup _start;
  final http.Client _client;
  final Directory _temp;
  bool _cancelled = false;
  static const _limit = 128 * 1024 * 1024;
  static const _timeout = Duration(seconds: 30);
  static const _hosts = {
    'github.com',
    'release-assets.githubusercontent.com',
    'objects.githubusercontent.com',
    'github-releases.githubusercontent.com',
  };

  @override
  void cancel() {
    _cancelled = true;
    _client.close();
  }

  void _check() {
    if (_cancelled) throw SetupFailure.cancelled;
  }

  Future<http.StreamedResponse> _get(Uri url, int limit) async {
    for (var i = 0; i < 5; i++) {
      _check();
      if (!url.isScheme('https') ||
          url.userInfo.isNotEmpty ||
          url.port != 443 ||
          !_hosts.contains(url.host)) {
        throw SetupFailure.invalid;
      }
      final request = http.Request('GET', url)
        ..followRedirects = false
        ..headers['Accept-Encoding'] = 'identity';
      final response = await _client.send(request).timeout(_timeout);
      if (response.statusCode == 200) {
        if ((response.contentLength ?? 0) > limit) throw SetupFailure.invalid;
        return response;
      }
      final target = response.headers['location'];
      await response.stream.listen(null).cancel();
      if (target == null ||
          !const {301, 302, 303, 307, 308}.contains(response.statusCode)) {
        throw SetupFailure.network;
      }
      url = url.resolve(target);
    }
    throw SetupFailure.invalid;
  }

  // The unauthenticated /latest redirect has no API digest. In that case
  // require one unambiguous entry from the same tag's checksum attachment.
  Future<String> _checksum(AppRelease release, String name) async {
    final digest = release.setupDigest;
    if (digest != null) return digest;
    const maxSize = 16 * 1024;
    final response = await _get(release.checksums, maxSize);
    final bytes = <int>[];
    await for (final part in response.stream.timeout(_timeout)) {
      _check();
      if (bytes.length + part.length > maxSize) throw SetupFailure.invalid;
      bytes.addAll(part);
    }
    final record = RegExp(r'^([a-fA-F0-9]{64}) [ *]([^\r\n]+)$');
    final matches = const LineSplitter()
        .convert(utf8.decode(bytes))
        .map(record.firstMatch)
        .whereType<RegExpMatch>()
        .where((m) => m[2] == name);
    return matches.singleOrNull?[1]?.toLowerCase() ??
        (throw SetupFailure.invalid);
  }

  @override
  Future<void> install(
    AppRelease release,
    void Function(double? fraction) progress,
  ) async {
    Directory? staging;
    File? file;
    var handedOff = false;
    try {
      _check();
      final url = release.download(ReleaseFile.setup);
      final name = ReleaseFile.setup.name(release.version);
      final expected = release.setupSize;
      if ((expected ?? 0) > _limit) throw SetupFailure.invalid;
      final checksum = await _checksum(release, name);
      final response = await _get(url, _limit);
      final length = expected ?? response.contentLength;
      if (expected != null &&
          response.contentLength != null &&
          response.contentLength != expected) {
        throw SetupFailure.invalid;
      }
      staging = await _temp.createTemp('DeadlockAtlas-setup-');
      file = File.fromUri(staging.uri.resolve(name));
      final sink = file.openWrite();
      var received = 0;
      var last = -1;
      try {
        await for (final data in response.stream.timeout(_timeout)) {
          _check();
          received += data.length;
          if (received > (length ?? _limit)) throw SetupFailure.invalid;
          sink.add(data);
          if (length != null && length > 0) {
            final step = (received * 100 ~/ length).clamp(0, 99);
            if (step != last) progress(step / 100);
            last = step;
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      _check();
      if (received == 0 || (length != null && length != received)) {
        throw SetupFailure.invalid;
      }
      progress(1);
      if ((await sha256.bind(file.openRead()).single).toString() != checksum) {
        throw SetupFailure.invalid;
      }
      _check();
      try {
        handedOff = await _start(file, url, checksum);
      } on Exception {
        throw SetupFailure.launch;
      }
      if (!handedOff) throw SetupFailure.launch;
    } on SetupFailure {
      rethrow;
    } on FormatException {
      throw SetupFailure.invalid;
    } on Exception {
      throw _cancelled ? SetupFailure.cancelled : SetupFailure.network;
    } finally {
      _client.close();
      if (!handedOff) {
        try {
          if (file != null && await file.exists()) await file.delete();
          await staging?.delete();
        } on FileSystemException {
          // A scanner may still hold a handle in the temporary folder.
        }
      }
    }
  }
}
