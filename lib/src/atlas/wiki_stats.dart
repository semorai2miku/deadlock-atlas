import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/wiki.dart';

/// 语义由 Wiki 卡片提供。游戏已返回同一属性时，沿用当前版本的数值与单位。
/// 少数近战值已经乘以英雄基础攻击，不能用接口中未加成的常数替换。
WikiMetric _resolve(WikiMetric metric, ItemEntry item) {
  final live = item.properties[metric.key];
  if (live == null || metric.computed) return metric;
  final value =
      metric.key == 'AbilityCharges' && int.tryParse(live.value) != null
      ? '${live.value}次'
      : live.value;
  return WikiMetric(
    key: metric.key,
    label: metric.label,
    tone: metric.tone,
    value: value,
    detail: live.detail.isEmpty ? metric.detail : live.detail,
  );
}

WikiMetric _plain(PropertyLine line) =>
    WikiMetric(label: line.label, value: line.value, detail: line.detail);

final class SkillReadings {
  SkillReadings(ItemEntry skill, WikiPage? page) {
    if (page == null) {
      values.addAll(skill.stats.map(_plain));
      return;
    }
    headers.addAll(page.headers.map((m) => _resolve(m, skill)));
    values.addAll(page.values.map((m) => _resolve(m, skill)));

    // 旧缓存没有内部属性名，无法区分同名行，不把它们重复堆在卡片下。
    final used = {
      ...page.hidden,
      ...headers.map((m) => m.key),
      ...values.map((m) => m.key),
      'SkipFrames',
    };
    for (final row in skill.properties.entries) {
      if (!used.contains(row.key)) extra.add(row.value);
    }
    if (values.isEmpty && extra.isNotEmpty) {
      values.addAll(extra.map(_plain));
      extra.clear();
    }
  }

  final headers = <WikiMetric>[];
  final values = <WikiMetric>[];
  final extra = <PropertyLine>[];
}

/// 保留物品的触发条件与顺序，Wiki 独有的状态时长跟随对应主动或被动效果。
List<WikiMetric> itemReadings(
  ItemEntry item,
  ItemSection section,
  WikiPage? page,
) {
  if (page == null) return section.stats.map(_plain).toList();
  final metrics = page.values;
  final byLine = <PropertyLine, WikiMetric>{
    for (final metric in metrics)
      ?item.properties[metric.key]: _resolve(metric, item),
  };
  final main = item.active ? ItemSectionType.active : ItemSectionType.passive;
  return [
    for (final line in section.stats) byLine[line] ?? _plain(line),
    if (section.type == main && item.properties.isNotEmpty)
      for (final metric in metrics)
        if (!item.properties.containsKey(metric.key) &&
            !section.stats.any((line) => line.label == metric.label))
          metric,
  ];
}
