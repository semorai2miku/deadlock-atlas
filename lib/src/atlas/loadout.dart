import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/reports.dart';

enum ChangeType { purchase, upgrade, unlock, level, removed, other }

typedef LoadoutEvent = ({int time, int id, ChangeType type, int? imbued});

/// 同一秒内的事件全部生效后才生成快照。技能未解锁时没有键，解锁后从 0 开始。
final class LoadoutFrame {
  const LoadoutFrame._(this.time, this.eventIndex, this.inventory, this.levels);
  final int time;
  final int eventIndex;
  final List<ItemEntry> inventory;
  final Map<int, int> levels;
  static const empty = LoadoutFrame._(0, -1, [], {});
}

typedef _Change = ({int time, int index, bool removal, ItemChange change});

/// 按公开记录还原出装和加点。合成消耗与出售都标记为移除。
final class Loadout {
  Loadout(List<ItemChange> changes, ItemCatalog catalog) {
    final events = <LoadoutEvent>[];
    final owned = <int, ItemEntry>{};
    final source = <int, int>{};
    final levels = <int, int>{};
    final ordered = _ordered(changes);
    for (final (i, step) in ordered.indexed) {
      final change = step.change;
      final id = change.id;
      final item = catalog.byId[id];
      final ChangeType type;
      if (step.removal) {
        type = ChangeType.removed;
        // 旧购买记录上的延后移除不能清掉已重新购买的同一件装备。
        if (source[id] == step.index) {
          source.remove(id);
          owned.remove(id);
          levels.remove(id);
        }
      } else if (item == null) {
        type = ChangeType.other;
      } else if (item.isAbility) {
        final unlock =
            change.upgrade == 0 ||
            (change.upgrade == null && !levels.containsKey(id));
        type = unlock ? ChangeType.unlock : ChangeType.level;
        levels[id] = unlock ? 0 : (levels[id] ?? 0) + 1;
        source[id] = step.index;
      } else {
        type = source.containsKey(id)
            ? ChangeType.upgrade
            : ChangeType.purchase;
        source[id] = step.index;
        if (item.variantOf == null) owned[id] = item;
      }
      events.add((
        time: step.time,
        id: id,
        type: type,
        imbued: step.removal ? null : change.imbued,
      ));
      if (i + 1 == ordered.length || step.time != ordered[i + 1].time) {
        _frames.add(
          LoadoutFrame._(
            step.time,
            i,
            List.unmodifiable(owned.values),
            Map.unmodifiable(levels),
          ),
        );
      }
    }
    history = List.unmodifiable(events);
    skills = List.unmodifiable(
      events.where(
        (e) => e.type == ChangeType.unlock || e.type == ChangeType.level,
      ),
    );
  }

  static List<_Change> _ordered(List<ItemChange> changes) {
    final steps = <_Change>[];
    for (final (index, change) in changes.indexed) {
      if (change.time < 0) continue;
      steps.add((
        time: change.time,
        index: index,
        removal: false,
        change: change,
      ));
      if (change.removed case final int t when t >= change.time) {
        steps.add((time: t, index: index, removal: true, change: change));
      }
    }
    // 相同时间优先移除旧购买，再按接口原始顺序处理新购、解锁与加点。
    return steps..sort((a, b) {
      final time = a.time.compareTo(b.time);
      if (time != 0) return time;
      final purchase = a.change.time.compareTo(b.change.time);
      if (purchase != 0) return purchase;
      final order = a.index.compareTo(b.index);
      if (order != 0) return order;
      return a.removal == b.removal ? 0 : (a.removal ? 1 : -1);
    });
  }

  late final List<LoadoutEvent> history;
  late final List<LoadoutEvent> skills;
  final _frames = <LoadoutFrame>[];
  int get lastTime => _frames.lastOrNull?.time ?? 0;
  List<ItemEntry> get inventory => _frames.lastOrNull?.inventory ?? const [];

  /// 返回指定时刻之前（含该秒）的最后一帧。拖动时只做二分查找。
  LoadoutFrame at(int time) {
    var first = 0;
    var end = _frames.length;
    while (first < end) {
      final mid = (first + end) ~/ 2;
      if (_frames[mid].time <= time) {
        first = mid + 1;
      } else {
        end = mid;
      }
    }
    return first == 0 ? LoadoutFrame.empty : _frames[first - 1];
  }
}
