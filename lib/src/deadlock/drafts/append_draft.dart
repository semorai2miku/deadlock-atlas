import 'dart:typed_data';

import 'package:luma/src/atlas/private_build.dart';
import 'package:luma/src/deadlock/drafts/build_cache.dart';
import 'package:luma/src/deadlock/drafts/hero_build_wire.dart';

/// Transform a snapshot in memory, then re-read the resulting record. The
/// destination account comes exclusively from the desktop host.
Uint8List appendDraft(
  Uint8List source,
  PrivateBuild build, {
  required int account,
  required int timestamp,
}) {
  try {
    final cache = BuildCache.read(source);
    if (cache.privateCount >= 255) throw const DraftFailure(DraftIssue.full);
    final taken = cache.lastIds.toSet();
    for (final entry in cache.drafts) {
      final info = draftIdentity(entry);
      taken.add(info.id);
      if (info.hero == build.hero &&
          info.name.trim().toLowerCase() == build.name.toLowerCase()) {
        throw const DraftFailure(DraftIssue.duplicate);
      }
    }
    var id = 2;
    while (taken.contains(id)) {
      id++;
    }
    final record = encodeDraft(
      build,
      id: id,
      account: account,
      timestamp: timestamp,
    );
    final updated = BuildCache.append(source, record);
    final info = draftIdentity(BuildCache.read(updated).drafts.last);
    if (info !=
        (id: id, hero: build.hero, account: account, name: build.name)) {
      throw const FormatException('Invalid draft round trip');
    }
    return updated;
  } on FormatException {
    throw const DraftFailure(DraftIssue.unsupported);
  }
}
