import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/desk/item_details.dart';
import 'package:luma/src/desk/sample_widgets.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// 连续切换英雄时只替换装备统计，英雄榜和图鉴素材保持可用。
class EquipmentStats extends StatefulWidget {
  const EquipmentStats(this.hero, this.period, {this.version = 0, super.key});
  final HeroSample hero;
  final MetaQuery period;
  final int version;

  @override
  State<EquipmentStats> createState() => _EquipmentStatsState();
}

class _EquipmentStatsState extends State<EquipmentStats> {
  String _category = '全部';
  bool _byWins = false;
  String _needle = '';

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final id = widget.hero.hero;
    return QueryView<ItemCatalog>(
      query: desk.api.items(),
      builder: (context, items, _) => QueryView<List<EquipmentSample>>(
        query: desk.api.equipmentStats(id, widget.period),
        refreshKey: widget.version,
        builder: (context, data, _) {
          final entries = items.value.byId;
          final rows =
              data.value.where((row) {
                final item = entries[row.item];
                return item != null &&
                    item.inShop &&
                    (_category == '全部' || item.category == _category) &&
                    item.name.toLowerCase().contains(_needle);
              }).toList()..sort((a, b) {
                if (_byWins) {
                  final wins = (b.results.winRate ?? -1).compareTo(
                    a.results.winRate ?? -1,
                  );
                  if (wins != 0) return wins;
                }
                return b.results.total.compareTo(a.results.total);
              });
          return LumaPanel(
            padding: EdgeInsets.zero,
            child: Expanded(
              child: ListView.builder(
                itemCount: rows.isEmpty ? 2 : rows.length + 1,
                padding: EdgeInsets.fromLTRB(
                  context.luma.padding,
                  context.luma.padding,
                  context.luma.padding,
                  14,
                ),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _HeroSummary(widget.hero),
                        const SizedBox(height: 18),
                        const Divider(),
                        const SizedBox(height: 14),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          runSpacing: 6,
                          spacing: 8,
                          children: [
                            Text('装备使用率', style: context.type.titleMedium),
                            SyncLine(data),
                          ],
                        ),
                        if (items.failure != null) SyncLine(items),
                        const SizedBox(height: 6),
                        Text(
                          '使用率按装备场次 ÷ 该英雄场次估算。购买后的胜率受购买时机影响，小样本仅供参考。',
                          style: context.type.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            SizedBox(
                              width: 145,
                              child: TextField(
                                key: const Key('equipment-filter'),
                                decoration: const InputDecoration(
                                  hintText: '查找装备',
                                  isDense: true,
                                  prefixIcon: Icon(Icons.search, size: 18),
                                ),
                                onChanged: (v) => setState(
                                  () => _needle = v.trim().toLowerCase(),
                                ),
                              ),
                            ),
                            DropdownButton<String>(
                              underline: const SizedBox.shrink(),
                              value: _category,
                              items: [
                                for (final category in ['全部', '武器', '活力', '元灵'])
                                  DropdownMenuItem(
                                    value: category,
                                    child: Text(category),
                                  ),
                              ],
                              onChanged: (name) {
                                if (name != null) {
                                  setState(() => _category = name);
                                }
                              },
                            ),
                            DropdownButton<bool>(
                              underline: const SizedBox.shrink(),
                              value: _byWins,
                              items: const [
                                DropdownMenuItem(
                                  value: false,
                                  child: Text('按使用率'),
                                ),
                                DropdownMenuItem(
                                  value: true,
                                  child: Text('按胜率'),
                                ),
                              ],
                              onChanged: (wins) {
                                if (wins != null) {
                                  setState(() => _byWins = wins);
                                }
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                      ],
                    );
                  }
                  if (rows.isEmpty) {
                    return const LumaStatus.empty(title: '没有符合条件的装备');
                  }
                  final row = rows[index - 1];
                  final item = entries[row.item]!;
                  return _EquipmentRow(item, row, widget.hero, items.value);
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HeroSummary extends StatelessWidget {
  const _HeroSummary(this.hero);
  final HeroSample hero;
  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            HeroIcon(hero.hero, size: 52),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    desk.heroName(hero.hero),
                    style: context.type.titleLarge,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                  Text(
                    '${amount(hero.results.total)} 场  ·  ${amount(hero.results.wins)} 胜',
                    style: context.type.bodySmall,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: '查看出装',
              icon: const Icon(Icons.layers_outlined),
              onPressed: () {
                desk.showBuilds(hero.hero);
                Navigator.of(context).popUntil((route) => route.isFirst);
              },
            ),
          ],
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 18,
          runSpacing: 8,
          children: [
            for (final order in [
              HeroOrder.winRate,
              HeroOrder.kda,
              HeroOrder.damage,
              HeroOrder.souls,
            ])
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(order.label, style: context.type.bodySmall),
                  Text(
                    order.format(hero),
                    style: context.type.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _EquipmentRow extends StatelessWidget {
  const _EquipmentRow(this.item, this.row, this.hero, this.catalog);
  final ItemCatalog catalog;
  final ItemEntry item;
  final EquipmentSample row;
  final HeroSample hero;

  @override
  Widget build(BuildContext context) {
    final usage = row.usage(hero);
    return InkWell(
      onTap: () => showItem(context, item, catalog: catalog),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 3),
        child: Row(
          children: [
            AtlasImage(item.image, size: 41, label: item.name),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    runSpacing: 3,
                    children: [
                      Text(item.name, style: context.type.titleSmall),
                      Text(
                        usage == null ? '—' : '${usage.toStringAsFixed(1)}%',
                        style: context.type.labelLarge?.copyWith(
                          color: context.colors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  LinearProgressIndicator(
                    value: (usage ?? 0) / 100,
                    minHeight: 4,
                    backgroundColor: context.luma.inset,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 10,
                    children: [
                      Text(
                        '${amount(row.results.total)} 场  ·  胜率 ${row.results.percentage}',
                        style: context.type.bodySmall,
                      ),
                      Text(
                        '平均购买 ${durationText(row.averageBuyTime)}',
                        style: context.type.bodySmall,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
