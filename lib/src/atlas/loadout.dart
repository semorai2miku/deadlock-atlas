import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/reports.dart';

enum ChangeType { purchase, upgrade, unlock, level, removed, other }

typedef LoadoutEvent = ({int time, int id, ChangeType type, int? imbued});

/// 通过图鉴区分装备和技能，不能按 upgrade_id 的大小判断类型。
/// 公开数据没有区分卖出与合成消耗，统一作为移除处理。
final class Loadout {
  Loadout(List<ItemChange> changes, ItemCatalog catalog) {
    final owned = <int, ItemEntry>{};
    final previous = <int, ItemChange>{};
    final events = <LoadoutEvent>[];
    for (final change in _chronological(changes, (v) => v.time)) {
      final item = catalog.byId[change.id];
      final ChangeType type;
      if (item == null) {
        type = ChangeType.other;
      } else if (item.isAbility) {
        type = change.upgrade == 0 ? ChangeType.unlock : ChangeType.level;
      } else {
        final before = previous[item.id];
        final active =
            before != null &&
            (before.removed == null || before.removed! > change.time);
        type = active ? ChangeType.upgrade : ChangeType.purchase;
        previous[item.id] = change;
        if (change.removed == null && item.variantOf == null) {
          owned[item.id] = item;
        } else {
          owned.remove(item.id);
        }
      }
      events.add((
        time: change.time,
        id: change.id,
        type: type,
        imbued: change.imbued,
      ));
      if (change.removed case final int t when t >= change.time) {
        events.add((
          time: t,
          id: change.id,
          type: ChangeType.removed,
          imbued: null,
        ));
      }
    }
    inventory = List.unmodifiable(owned.values);
    history = List<LoadoutEvent>.unmodifiable(
      _chronological<LoadoutEvent>(events, (v) => v.time),
    );
  }

  /// 保留同一秒内的接口顺序，技能和装备记录都可能共用时间戳。
  static Iterable<T> _chronological<T>(List<T> rows, int Function(T) time) {
    final index = rows.indexed.toList()
      ..sort((a, b) {
        final order = time(a.$2).compareTo(time(b.$2));
        return order == 0 ? a.$1.compareTo(b.$1) : order;
      });
    return index.map((row) => row.$2);
  }

  late final List<ItemEntry> inventory;
  late final List<LoadoutEvent> history;
}
