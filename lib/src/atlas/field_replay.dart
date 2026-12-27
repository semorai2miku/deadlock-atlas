import 'dart:typed_data';

import 'package:luma/src/atlas/field_map.dart';

typedef FieldSample = ({FieldPoint? point, int? health});
typedef FieldDeath = ({int second, int slot, int? killer, FieldPoint position});

/// 单条赛后轨迹只保留二维坐标和可选的生命百分比。
/// 每个样本 5 字节，缺测和 0 血分别表示，拖动时间条可直接定位。
final class FieldTrack {
  FieldTrack({
    required this.slot,
    required this.team,
    required this.hero,
    required this.interval,
    required Uint8List samples,
  }) : _data = ByteData.sublistView(samples).asUnmodifiableView();

  final int slot;
  final int team;
  final int hero;
  final int interval;
  final ByteData _data;

  static const stride = 5;
  static const absent = 255;
  static const noHealth = 254;

  int get length => _data.lengthInBytes ~/ stride;

  FieldSample? sample(int second) {
    final index = second ~/ interval;
    if (second < 0 || index >= length) return null;
    final offset = index * stride;
    final hp = _data.getUint8(offset + 4);
    if (hp == absent) return null;
    if (hp == 0) return (point: null, health: 0);
    return (
      point: (
        x: _data.getInt16(offset).toDouble(),
        y: _data.getInt16(offset + 2).toDouble(),
      ),
      health: hp <= 100 ? hp : null,
    );
  }

  /// 复活、缺测和长距离传送会切断轨迹，避免绘制并不存在的穿越路径。
  Iterable<FieldPoint> trail(int second, {int seconds = 8}) sync* {
    FieldPoint? previous;
    for (var t = second; t >= 0 && t >= second - seconds; t -= interval) {
      final now = sample(t)?.point;
      if (now == null) break;
      if (previous != null) {
        final dx = previous.x - now.x;
        final dy = previous.y - now.y;
        final limit = 1800.0 * interval;
        if (dx * dx + dy * dy > limit * limit) break;
      }
      yield now;
      previous = now;
    }
  }
}

final class FieldReplay {
  const FieldReplay({
    required this.match,
    required this.duration,
    required this.supported,
    required this.tracks,
    required this.deaths,
    required this.destroyed,
  });
  final int match;
  final int duration;
  final bool supported;
  final List<FieldTrack> tracks;
  final List<FieldDeath> deaths;
  final Map<Objective, int> destroyed;

  bool get hasPaths => tracks.any((track) => track.length > 0);
  bool get hasEvents => deaths.isNotEmpty || destroyed.isNotEmpty;

  // Event timestamps are more precise than the sampled health of the last
  // frame before death. Retain the raw sample for offline validation.
  FieldSample? at(FieldTrack player, int second) {
    for (final death in deaths) {
      if (death.second > second) break;
      if (death.slot == player.slot && death.second == second) {
        return (point: null, health: 0);
      }
    }
    return player.sample(second);
  }

  FieldTrack? bySlot(int? slot) {
    for (final track in tracks) {
      if (track.slot == slot) return track;
    }
    return null;
  }

  bool lost(FieldSite site, int second) {
    final time = destroyed[site.objective];
    return time != null && time <= second;
  }
}
