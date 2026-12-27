import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/atlas/field_replay.dart';
import 'package:luma/src/deadlock/codec.dart';
import 'package:luma/src/deadlock/replay_codec.dart';

Map<String, Object?> _fixture({
  int game = 1,
  bool paths = true,
  List<int?> xs = const [0, 1, 2, 3, 3, 7, 10],
  List<int?> hp = const [75, 50, 45, 15, 0, 60, 100],
  int duration = 6,
}) => {
  'match_info': {
    'duration_s': duration,
    'match_id': 123,
    'game_mode': game,
    'players': [
      {
        'team': 1,
        'hero_id': 51,
        'player_slot': 7,
        'account_id': 123456789,
        'death_details': [
          {
            'game_time_s': 3,
            'killer_player_slot': 1,
            'death_pos': {'x': -401.1, 'y': 299.8},
          },
        ],
      },
      {'team': 0, 'hero_id': 3, 'player_slot': 1, 'account_id': 77777},
    ],
    if (paths)
      'match_paths': {
        'version': 1,
        'interval_s': 1.0,
        'x_resolution': 10,
        'y_resolution': 100,
        'paths': [
          {
            'player_slot': 7,
            'x_min': -1000.0,
            'x_max': 1000.0,
            'y_min': 0,
            'y_max': 1000,
            'x_pos': xs,
            'y_pos': [0, 10, 20, 30, 40, 50, 60, 70],
            'health': hp,
          },
        ],
      },
    'objectives': [
      {'team': 0, 'team_objective_id': 4, 'destroyed_time_s': 5},
      {'team': 1, 'team_objective_id': 1, 'destroyed_time_s': 0},
    ],
  },
};

FieldReplay _open(Map<String, Object?> source) {
  final cached = compactResponse(
    jsonEncode(source),
    '/v1/matches/123/metadata',
    null,
  );
  expect(cached, isNot(contains('account_id')));
  expect(cached, isNot(contains('123456789')));
  return replayFrom(jsonDecode(cached), 123);
}

void main() {
  test('双方按槽位关联，保留血量和真实事件，建筑只在有效时间后熄灭', () {
    final replay = _open(_fixture());
    expect(replay.tracks.first.slot, 1);
    expect(replay.bySlot(1)!.sample(3), isNull);
    final player = replay.bySlot(7)!;
    expect(player.sample(0)?.point, (x: -1000.0, y: 0.0));
    expect(player.sample(3)?.point, (x: -400.0, y: 300.0));
    expect(replay.at(player, 3), (point: null, health: 0));
    expect(player.sample(4), (point: null, health: 0));
    expect(player.sample(6)?.health, 100);
    expect(player.sample(7), isNull);
    expect(player.trail(6).length, 2);
    expect(replay.deaths.single.position, (x: -401.0, y: 300.0));
    expect(replay.deaths.single.killer, 1);
    expect(replay.destroyed, hasLength(1));
    const tower = FieldSite(
      SiteKind.guardian,
      (x: 0, y: 0),
      objective: (team: 0, id: 4),
    );
    expect(replay.lost(tower, 4), isFalse);
    expect(replay.lost(tower, 5), isTrue);
  });

  test('多出的采样帧用已知阵亡校准，残缺轨迹不补齐也不推算血量', () {
    final aligned = _open(
      _fixture(duration: 5, hp: [100, 90, 80, 70, 60, 0, 98]),
    ).bySlot(7)!;
    expect(aligned.sample(4)?.health, 0);
    expect(aligned.sample(5)?.health, 98);
    final short = _open(_fixture(xs: [0, null, 3, 11, 2], hp: [])).bySlot(7)!;
    expect(short.sample(1), isNull);
    expect(short.sample(2)?.health, isNull);
    expect(short.sample(2)?.point, isNotNull);
    expect(short.sample(3), isNull);
    expect(short.sample(6), isNull);
    expect(short.trail(4), hasLength(1));
    final teleport = _open(_fixture(xs: [0, 0, 10])).bySlot(7)!;
    expect(teleport.trail(2), hasLength(1));
  });

  test('缺轨迹可单看阵亡，乱斗不会套用三路位置，错误对局与损坏缓存被拒绝', () {
    final events = _open(_fixture(paths: false));
    expect(events.hasPaths, isFalse);
    expect(events.hasEvents, isTrue);
    final brawl = _open(_fixture(game: 4));
    expect(brawl.supported, isFalse);
    expect(brawl.hasPaths, isFalse);
    expect(brawl.hasEvents, isFalse);
    expect(() => compactReplay(_fixture(), 321), throwsFormatException);
    expect(
      () => replayFrom(compactReplay(_fixture(), 123), 456),
      throwsFormatException,
    );
    expect(() => replayFrom({}, 123), throwsFormatException);
  });
}
