import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/private_build.dart';
import 'package:luma/src/deadlock/drafts/append_draft.dart';

/// The game cache and its backup never leave this device. Only the native
/// host knows their locations. Conversion runs off the UI isolate.
final class SteamDraftGateway implements DraftGateway {
  const SteamDraftGateway();
  static const _channel = MethodChannel('dev.semorai.luma/steam');

  static SteamDraftGateway? get current =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows
          ? const SteamDraftGateway()
          : null;

  static Future<Object?> _call(String method, [Object? argument]) async {
    try {
      return await _channel.invokeMethod<Object?>(method, argument);
    } on PlatformException catch (error) {
      throw DraftFailure(
        DraftIssue.values.asNameMap()[error.code] ?? DraftIssue.access,
      );
    } on MissingPluginException {
      throw const DraftFailure(DraftIssue.unsupported);
    }
  }

  @override
  Future<PendingDraft> prepare(PrivateBuild build) async {
    final snapshot = await _call('readBuilds');
    if (snapshot case [final int account, final Uint8List bytes]
        when PlayerId.valid(account)) {
      final after = await _convert(bytes, build, account);
      return PendingDraft(account, () async {
        await _call('commitBuilds', [account, bytes, after]);
      });
    }
    throw const DraftFailure(DraftIssue.unsupported);
  }

  static Future<Uint8List> _convert(
    Uint8List bytes,
    PrivateBuild build,
    int account,
  ) => Isolate.run(
    () => appendDraft(
      bytes,
      build,
      account: account,
      timestamp: DateTime.now().millisecondsSinceEpoch ~/ 1000,
    ),
  );
}
