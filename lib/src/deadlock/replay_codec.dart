import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/atlas/field_replay.dart';
import 'package:luma/src/deadlock/json_fields.dart';

const _maxDuration = 4 * 3600;
const _maxSlot = 24;

int? _team(Object? value) => switch (value) {
  'Team0' || 0 => 0,
  'Team1' || 1 => 1,
  _ => null,
};

int? _slot(Object? value) =>
    value is int && value >= 0 && value <= _maxSlot ? value : null;
double? _coordinate(Object? value) =>
    value is num && value.abs() < 32000 ? value.toDouble() : null;
List<Json> _rows(Object? data) => data == null ? const [] : rows(data);

/// 大响应只在网络隔离区展开一次，缓存不包含玩家账号、语音或游戏外资料。
Json compactReplay(Object? json, int match) {
  final game = fields(fields(json)['match_info']);
  final duration = positive(game['duration_s']);
  if (game['match_id'] != match || duration > _maxDuration) {
    throw const FormatException('Replay header');
  }
  final standard = const {1, 'Normal', 'normal'}.contains(game['game_mode']);
  final paths = fields(game['match_paths']);
  final spacing = paths['interval_s'];
  final interval =
      spacing is num &&
          spacing > 0 &&
          spacing <= 60 &&
          spacing == spacing.toInt()
      ? spacing.toInt()
      : 0;
  final canDecode = paths['version'] == 1 && interval > 0 && interval <= 60;
  final records = <int, Json>{};
  if (standard && canDecode) {
    for (final path in _rows(paths['paths'])) {
      final slot = _slot(path['player_slot']);
      if (slot != null) records[slot] = path;
    }
  }

  final objectives = <List<int>>[];
  final deaths = <List<int?>>[];
  final tracks = <Json>[];
  if (standard) {
    final seen = <int>{};
    for (final player in _rows(game['players'])) {
      final slot = _slot(player['player_slot']);
      final team = _team(player['team']);
      final hero = number(player['hero_id']);
      if (slot == null ||
          !seen.add(slot) ||
          team == null ||
          hero == null ||
          hero <= 0) {
        continue;
      }
      final details = _rows(player['death_details']);
      final times = <int>[];
      for (final e in details) {
        final time = number(e['game_time_s']);
        if (time == null || time < 0 || time > duration) continue;
        times.add(time);
        final position = fields(e['death_pos']);
        final x = _coordinate(position['x']);
        final y = _coordinate(position['y']);
        if (x == null || y == null) continue;
        deaths.add([
          time,
          slot,
          _slot(e['killer_player_slot']),
          x.round(),
          y.round(),
        ]);
      }
      tracks.add({
        'slot': slot,
        'team': team,
        'hero': hero,
        if (records[slot] case final path?)
          'samples': _encodePath(
            paths,
            path,
            interval,
            duration,
            times..sort(),
          ),
      });
    }
    for (final target in _rows(game['objectives'])) {
      final time = number(target['destroyed_time_s']) ?? 0;
      final team = _team(target['team']);
      final id = number(target['team_objective_id']);
      if (team != null &&
          id != null &&
          id >= 0 &&
          id <= 32 &&
          time > 0 &&
          time <= duration) {
        objectives.add([team, id, time]);
      }
    }
  }
  return {
    'match': match,
    'duration': duration,
    'standard': standard,
    'interval': canDecode ? interval : 1,
    'players': tracks,
    'deaths': deaths,
    'objectives': objectives,
  };
}

String _encodePath(
  Json paths,
  Json path,
  int interval,
  int duration,
  List<int> deaths,
) {
  final xs = path['x_pos'];
  final ys = path['y_pos'];
  final health = path['health'] is List<Object?>
      ? path['health'] as List<Object?>
      : const <Object?>[];
  final minX = _coordinate(path['x_min']);
  final minY = _coordinate(path['y_min']);
  final maxX = _coordinate(path['x_max']);
  final maxY = _coordinate(path['y_max']);
  final xScale = number(paths['x_resolution']) ?? 0;
  final yScale = number(paths['y_resolution']) ?? 0;
  if (xs is! List<Object?> ||
      ys is! List<Object?> ||
      minX == null ||
      minY == null ||
      maxX == null ||
      maxY == null ||
      minX > maxX ||
      minY > maxY ||
      xScale <= 0 ||
      yScale <= 0) {
    return '';
  }
  final slots = duration ~/ interval + 1;
  final count = min(xs.length, ys.length);
  final length = min(slots, count);
  final bytes = ByteData(length * FieldTrack.stride);

  // 有些长局中会多出少量采样。仅在有多余帧且阵亡记录和血量
  // 跳变能够配对时修正之后的偏移。短轨迹不拉伸，不补帧。
  final corrections = <int, int>{};
  final excess = min(30, count - slots);
  var shift = 0;
  if (excess > 0 && health.length >= count) {
    for (final time in deaths) {
      final frame = time ~/ interval + 1;
      for (var d = shift; d <= excess && frame + d < count; d++) {
        final index = frame + d;
        if (health[index] == 0 && (number(health[index - 1]) ?? 0) > 0) {
          shift = d;
          corrections[frame] = shift;
          break;
        }
      }
    }
  }
  shift = 0;
  for (var i = 0; i < length; i++) {
    shift = corrections[i] ?? shift;
    final j = i + shift;
    final offset = i * FieldTrack.stride;
    final x = number(xs[j]);
    final y = number(ys[j]);
    if (x == null || y == null || x < 0 || y < 0 || x > xScale || y > yScale) {
      bytes.setUint8(offset + 4, FieldTrack.absent);
      continue;
    }
    final hp = j < health.length ? number(health[j]) : null;
    bytes.setInt16(offset, (minX + (maxX - minX) * x / xScale).round());
    bytes.setInt16(offset + 2, (minY + (maxY - minY) * y / yScale).round());
    bytes.setUint8(
      offset + 4,
      hp != null && hp >= 0 && hp <= 100 ? hp : FieldTrack.noHealth,
    );
  }
  return base64Encode(bytes.buffer.asUint8List());
}

FieldReplay replayFrom(Object? json, int match) {
  final data = fields(json);
  final duration = positive(data['duration']);
  final interval = positive(data['interval']);
  if (match != data['match'] ||
      duration > _maxDuration ||
      interval > 60 ||
      data['standard'] is! bool ||
      data['deaths'] is! List<Object?> ||
      data['objectives'] is! List<Object?>) {
    throw const FormatException('Cached replay');
  }
  final tracks = <FieldTrack>[];
  final seen = <int>{};
  for (final item in rows(data['players'])) {
    final slot = _slot(item['slot']);
    final team = _team(item['team']);
    final raw = item['samples'] ?? '';
    if (slot == null || !seen.add(slot) || team == null || raw is! String) {
      throw const FormatException('Replay player');
    }
    final samples = base64Decode(raw);
    if (samples.length % FieldTrack.stride != 0 ||
        samples.length > (duration ~/ interval + 1) * FieldTrack.stride) {
      throw const FormatException('Replay path');
    }
    tracks.add(
      FieldTrack(
        slot: slot,
        team: team,
        hero: positive(item['hero']),
        interval: interval,
        samples: samples,
      ),
    );
  }
  tracks.sort(
    (a, b) =>
        a.team != b.team ? a.team.compareTo(b.team) : a.slot.compareTo(b.slot),
  );
  final deaths = <FieldDeath>[];
  for (final value in data['deaths'] as List<Object?>) {
    if (value
        case [
          final int time,
          final int slot,
          final int? killer,
          final int x,
          final int y,
        ]
        when time >= 0 && time <= duration && seen.contains(slot)) {
      deaths.add((
        second: time,
        slot: slot,
        killer: killer,
        position: (x: x.toDouble(), y: y.toDouble()),
      ));
    }
  }
  deaths.sort((a, b) => a.second.compareTo(b.second));
  final destroyed = <Objective, int>{};
  for (final value in data['objectives'] as List<Object?>) {
    if (value case [final int team, final int id, final int time]
        when time > 0 && time <= duration) {
      destroyed[(team: team, id: id)] = time;
    }
  }
  return FieldReplay(
    match: match,
    duration: duration,
    supported: data['standard'] as bool,
    tracks: tracks,
    deaths: deaths,
    destroyed: destroyed,
  );
}
