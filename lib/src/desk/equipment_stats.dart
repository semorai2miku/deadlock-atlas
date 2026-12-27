import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/desk/game_labels.dart';
import 'package:luma/src/desk/item_details.dart';
import 'package:luma/src/desk/sample_widgets.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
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
                            Text(
                              context.l10n.itemUsage,
                              style: context.type.titleMedium,
                            ),
                            SyncLine(data),
                          ],
                        ),
                        if (items.failure != null) SyncLine(items),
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
                                decoration: InputDecoration(
                                  hintText: context.l10n.searchGear,
                                  isDense: true,
                                  prefixIcon: const Icon(
                                    Icons.search,
                                    size: 18,
                                  ),
                                ),
                                onChanged: (v) => setState(
                                  () => _needle = v.trim().toLowerCase(),
                                ),
                              ),
                            ),
                            LumaSelect<String>(
                              value: _category,
                              options: const ['全部', '武器', '活力', '元灵'],
                              width: context.isEnglish ? 114 : 84,
                              label: context.l10n.categoryName,
                              onChanged: (category) =>
                                  setState(() => _category = category),
                            ),
                            LumaSelect<bool>(
                              value: _byWins,
                              width: 112,
                              options: const [false, true],
                              label: (wins) => wins
                                  ? context.l10n.sortWinRate
                                  : context.l10n.sortUsage,
                              onChanged: (wins) =>
                                  setState(() => _byWins = wins),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                      ],
                    );
                  }
                  if (rows.isEmpty) {
                    return LumaStatus.empty(title: context.l10n.emptyGear);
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
                    context.l10n.gamesWins(
                      amount(hero.results.total),
                      amount(hero.results.wins),
                    ),
                    style: context.type.bodySmall,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: context.l10n.viewHeroRanking,
              icon: const Icon(Icons.emoji_events_outlined),
              onPressed: () {
                desk.showHeroRanking(hero.hero);
                final navigator = Navigator.of(context);
                if (navigator.canPop()) navigator.pop();
              },
            ),
            IconButton(
              tooltip: context.l10n.viewBuilds,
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
                  Text(order.label(context), style: context.type.bodySmall),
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
            ItemIcon(item, size: 41),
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
                        context.l10n.gamesWinRate(
                          amount(row.results.total),
                          row.results.percentage,
                        ),
                        style: context.type.bodySmall,
                      ),
                      Text(
                        context.l10n.avgBoughtAt(
                          durationText(row.averageBuyTime),
                        ),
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
