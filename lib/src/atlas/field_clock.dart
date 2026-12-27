import 'package:luma/src/atlas/field_map.dart';

enum SitePhase { fixed, waiting, available, scheduled, possible }

/// 一个时间点的推演结果。固定刷新、随机事件与清完后重生有不同的语义。
typedef SiteState = ({SitePhase phase, int? next});

final class FieldClock {
  FieldClock(this.map);

  final FieldMap map;
  final _clears = <FieldSite, List<int>>{};

  bool get modified => _clears.isNotEmpty;
  void reset() => _clears.clear();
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
    return true;
  }

  void undo(FieldSite site) {
    final history = _clears[site];
    if (history == null) return;
    history.removeLast();
    if (history.isEmpty) _clears.remove(site);
  }
}
