import 'dart:convert';
import 'dart:math';

import 'package:luma/foundation.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/codec.dart';

import 'sample_feeds.dart';

/// Deterministic test-only positions. Production queries never invent samples.
void seedReplay(MemoryDocuments docs, {int id = 71234, String? source}) {
  final api = DeadlockApi(ResourceCache(docs, GameDocuments(SampleFeeds())));
  final resource = api.replay(id).resource;
  final body = compactResponse(
    source ?? jsonEncode(_recording(id)),
    resource.uri.path,
    null,
  );
  final now = DateTime.now().toUtc();
  docs.values[resource.key] = CachedDocument(
    body: body,
    checkedAt: now,
    expiresAt: now.add(const Duration(hours: 1)),
    lifetime: const Duration(hours: 1),
  );
}

Map<String, Object?> _recording(int id) {
  const heroes = [1, 2, 3, 4, 6, 7, 8, 10, 11, 12, 13, 72];
  const seconds = 720;
  return {
    'match_info': {
      'match_id': id,
      'duration_s': seconds,
      'game_mode': 1,
      'objectives': [
        {'team': 0, 'team_objective_id': 4, 'destroyed_time_s': 180},
      ],
      'players': [
        for (final (i, hero) in heroes.indexed)
          {
            'player_slot': i + 1,
            'hero_id': hero,
            'team': i ~/ 6,
            if (i == 6 || i == 0)
              'death_details': [
                {
                  'game_time_s': i == 6 ? 135 : 85,
                  'killer_player_slot': i == 6 ? 1 : 7,
                  'death_pos': {'x': 468, 'y': 21},
                },
              ],
          },
      ],
      'match_paths': {
        'version': 1,
        'interval_s': 1.0,
        'x_resolution': 16000,
        'y_resolution': 16000,
        'paths': [
          for (var i = 0; i < 12; i++)
            {
              'player_slot': i + 1,
              'x_min': -8000,
              'x_max': 8000,
              'y_min': -8000,
              'y_max': 8000,
              'x_pos': [
                for (var t = 0; t <= seconds; t++)
                  1700 + i % 6 * 2450 + (920 * sin(i + t / 9)).round(),
              ],
              'y_pos': [
                for (var t = 0; t <= seconds; t++)
                  5400 + (i ~/ 6) * 5200 + (2100 * cos(i + t / 11)).round(),
              ],
              'health': [
                for (var t = 0; t <= seconds; t++)
                  if (i == 0 && t > 85 && t < 100 ||
                      i == 6 && t > 135 && t < 145)
                    0
                  else
                    41 + (t + i * 7) % 60,
              ],
            },
        ],
      },
    },
  };
}
