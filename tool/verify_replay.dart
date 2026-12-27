import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:luma/src/deadlock/codec.dart';
import 'package:luma/src/deadlock/replay_codec.dart';

/// Inspect a local response without retaining the source or printing player identities.
void main(List<String> args) {
  if (args.length != 2) {
    throw ArgumentError('verify_replay.dart <match ID> <file>');
  }
  final id = int.parse(args.first);
  final body = File(args.last).readAsStringSync();
  final reduced = compactResponse(body, '/v1/matches/$id/metadata', null);
  final replay = replayFrom(jsonDecode(reduced), id);
  final distances = <double>[];
  for (final e in replay.deaths) {
    final location = replay.bySlot(e.slot)?.sample(e.second)?.point;
    if (location == null) continue;
    final dx = location.x - e.position.x;
    final dy = location.y - e.position.y;
    distances.add(sqrt(dx * dx + dy * dy));
  }
  distances.sort();
  final median = distances.isEmpty
      ? '—'
      : distances[distances.length ~/ 2].round();
  stdout.writeln(
    '${body.length} → ${reduced.length} · '
    '${replay.duration}s · ${replay.tracks.where((t) => t.length > 0).length} tracks · '
    '${replay.destroyed.length} objectives · ${distances.length}/${replay.deaths.length} '
    'paired deaths · median displacement $median units',
  );
}
