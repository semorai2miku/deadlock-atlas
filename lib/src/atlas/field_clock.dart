import 'package:luma/src/atlas/field_map.dart';

enum SitePhase { fixed, waiting, available, scheduled, possible }

/// 一个时间点的推演结果。固定刷新、随机事件与清完后重生有不同的语义。
typedef SiteState = ({SitePhase phase, int? next});

typedef FieldMoment = ({int second, SiteKind? kind, FieldSite? site});

final class FieldClock {
  FieldClock(this.map);

  final FieldMap map;
  final _clears = <FieldSite, List<int>>{};

  // 清空和撤销会改变后续的计时点，拖动或播放只需要查已排序的时间表。
  List<FieldMoment>? _moments;
  static const duration = 90 * 60;

  int _revision = 0;
  int get revision => _revision;
  bool get modified => _clears.isNotEmpty;
  void reset() {
    _clears.clear();
    _invalidate();
  }

  void _invalidate() {
    _moments = null;
    _revision++;
  }

  // 计时文本逐秒更新，地图标记只有跨过刷新或清理时刻才会改变。
  bool markersChanged(int from, int to) {
    if (from == to) return false;
    if (from > to) return markersChanged(to, from);
    bool crossed(int time) => time > from && time <= to;
    for (final event in moments) {
      if (event.second > to) break;
      if (crossed(event.second)) return true;
    }
    return _clears.values.any((history) => history.any(crossed));
  }

  List<FieldMoment> get moments => _moments ??= _schedule();

  List<FieldMoment> _schedule() {
    final bySecond = <int, FieldMoment>{0: (second: 0, kind: null, site: null)};
    // 同秒的事件共用一个停靠点，优先选中手动计时的具体地点。
    for (final entry in _clears.entries) {
      final site = entry.key;
      for (final at in entry.value) {
        final second = at + map.timers[site.kind]!.interval;
        if (second <= duration) {
          bySecond[second] = (second: second, kind: site.kind, site: site);
        }
      }
    }
    void add(int second, SiteKind kind) {
      if (second > duration) return;
      bySecond.putIfAbsent(
        second,
        () => (second: second, kind: kind, site: null),
      );
    }

    for (final kind in highlights) {
      final rule = map.timers[kind];
      if (rule != null) add(rule.first, kind);
    }
    for (final entry in map.timers.entries) {
      final kind = entry.key;
      final rule = entry.value;
      add(rule.first, kind);
      if (kind.respawnsOnClear || kind == SiteKind.rift) continue;
      for (
        var at = rule.first + rule.interval;
        at <= duration;
        at += rule.interval
      ) {
        add(at, kind);
      }
    }
    final sorted = bySecond.values.toList()
      ..sort((a, b) => a.second.compareTo(b.second));
    return List.unmodifiable(sorted);
  }

  static const highlights = [
    SiteKind.weak,
    SiteKind.crate,
    SiteKind.bridge,
    SiteKind.strong,
    SiteKind.urn,
    SiteKind.rift,
  ];

  FieldMoment? next(int second) =>
      moments.where((m) => m.second > second).firstOrNull;

  FieldMoment? previous(int second) =>
      moments.reversed.where((m) => m.second < second).firstOrNull;
  bool canUndo(FieldSite site) => _clears.containsKey(site);

  SiteState read(FieldSite site, int second) {
    final rule = map.timers[site.kind];
    if (rule == null) return (phase: SitePhase.fixed, next: null);
    final first = rule.first;
    if (site.kind == SiteKind.rift) {
      // 只标注首个可能窗口。次数越多，实际时间的偏移越大。
      return (
        phase: SitePhase.possible,
        next: second < first - 60 ? first - 60 : null,
      );
    }
    if (second < first) return (phase: SitePhase.waiting, next: first);
    if (site.kind.respawnsOnClear) {
      final clears = _clears[site];
      if (clears != null) {
        for (final last in clears.reversed) {
          if (last > second) continue;
          final back = last + rule.interval;
          if (second < back) return (phase: SitePhase.waiting, next: back);
          break;
        }
      }
      return (phase: SitePhase.available, next: null);
    }

    final cycle = (second - first) ~/ rule.interval;
    final next = first + (cycle + 1) * rule.interval;
    if (site.kind == SiteKind.urn) {
      // 首次在黄线。运送过程可能推迟下一次，这里仅标出常规轮换侧。
      final active = cycle.isEven == (site.position.x < 0);
      return (
        phase: active ? SitePhase.possible : SitePhase.waiting,
        next: next,
      );
    }
    return (phase: SitePhase.scheduled, next: next);
  }

  bool clear(FieldSite site, int second) {
    if (read(site, second).phase != SitePhase.available) return false;
    final history = _clears.putIfAbsent(site, () => []);
    // 回到较早时间重新清理后，舍弃该点原先的后续操作。
    history.removeWhere((t) => t >= second);
    history.add(second);
    _invalidate();
    return true;
  }

  void undo(FieldSite site) {
    final history = _clears[site];
    if (history == null) return;
    history.removeLast();
    _invalidate();
    if (history.isEmpty) _clears.remove(site);
  }
}
