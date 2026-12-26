import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/desk/equipment_stats.dart';
import 'package:luma/src/desk/sample_widgets.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

class StatsPage extends StatefulWidget {
  const StatsPage({super.key});
  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  SampleWindow _period = SampleWindow();
  HeroOrder _order = HeroOrder.winRate;
  int? _hero;
  String _search = '';
  int _version = 0;

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHead(
          '英雄数据',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PeriodChoice(_period, (value) => setState(() => _period = value)),
              IconButton(
                tooltip: '刷新统计',
                onPressed: () => setState(() {
                  _version++;
                  _period = SampleWindow(days: _period.days);
                }),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        Expanded(
          child: QueryView<List<HeroSample>>(
            query: desk.api.heroStats(_period),
            refreshKey: _version,
            builder: (context, data, _) {
              final rows = orderHeroes(
                data.value.where((r) {
                  final hero = desk.heroes[r.hero];
                  if (hero == null && desk.heroes.isNotEmpty) return false;
                  return _search.isEmpty || (hero?.matches(_search) ?? false);
                }),
                _order,
              );
              final chosen =
                  rows.where((h) => h.hero == _hero).firstOrNull ??
                  rows.firstOrNull;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    runSpacing: 5,
                    children: [
                      Text(
                        '天梯与匹配  ·  6v6  ·  UTC 自然日',
                        style: context.type.bodySmall,
                      ),
                      SyncLine(data),
                    ],
                  ),
                  SizedBox(height: context.luma.gap),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: context.luma.gap),
                      child: LumaResponsive(
                        select: (width) => width >= 847,
                        builder: (wide) {
                          final ranking = LumaPanel(
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                            child: Expanded(
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          key: const Key('stats-filter'),
                                          decoration: const InputDecoration(
                                            hintText: '筛选英雄',
                                            isDense: true,
                                            prefixIcon: Icon(
                                              Icons.search_rounded,
                                              size: 20,
                                            ),
                                          ),
                                          onChanged: (v) => setState(
                                            () => _search = v.trim(),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      DropdownButton<HeroOrder>(
                                        key: const Key('stats-order'),
                                        underline: const SizedBox.shrink(),
                                        value: _order,
                                        items: [
                                          for (final order in HeroOrder.values)
                                            DropdownMenuItem(
                                              value: order,
                                              child: Text(order.label),
                                            ),
                                        ],
                                        onChanged: (order) {
                                          if (order != null) {
                                            setState(() => _order = order);
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Expanded(
                                    child: rows.isEmpty
                                        ? const Center(
                                            child: LumaStatus.empty(
                                              title: '没有符合条件的英雄',
                                            ),
                                          )
                                        : ListView.builder(
                                            key: ValueKey((
                                              _order,
                                              _search,
                                              _period.days,
                                            )),
                                            itemCount: rows.length,
                                            itemBuilder: (context, index) {
                                              final row = rows[index];
                                              return HeroStanding(
                                                row,
                                                key: ValueKey(
                                                  'stats-hero-${row.hero}',
                                                ),
                                                index: index,
                                                order: _order,
                                                selected: wide && row == chosen,
                                                onTap: () {
                                                  setState(
                                                    () => _hero = row.hero,
                                                  );
                                                  if (!wide) {
                                                    openHeroStats(
                                                      context,
                                                      row,
                                                      _period,
                                                    );
                                                  }
                                                },
                                              );
                                            },
                                          ),
                                  ),
                                ],
                              ),
                            ),
                          );
                          if (!wide) return ranking;
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(flex: 39, child: ranking),
                              SizedBox(width: context.luma.gap),
                              Expanded(
                                flex: 61,
                                child: chosen == null
                                    ? const SizedBox.shrink()
                                    : EquipmentStats(
                                        chosen,
                                        _period,
                                        version: _version,
                                        key: ValueKey((
                                          chosen.hero,
                                          _period.days,
                                        )),
                                      ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

void openHeroStats(BuildContext context, HeroSample row, SampleWindow period) {
  final name = AtlasScope.read(context).heroName(row.hero);
  pushPage(
    context,
    PageRouteFrame(
      title: '$name · 近 ${period.days} 天',
      body: EquipmentStats(row, period),
    ),
  );
}
