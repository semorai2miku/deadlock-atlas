import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/deadlock/query.dart';
import 'package:luma/src/desk/equipment_stats.dart';
import 'package:luma/src/desk/meta_filters.dart';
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
  final _searchController = TextEditingController();
  HeroOrder _order = HeroOrder.winRate;
  int? _hero;
  String _search = '';
  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    return VersionedStats(
      builder: (context, filter, versions) {
        final version = desk.statistics.revision;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LumaResponsive(
              select: (width) => width >= 780,
              builder: (wide) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PageHead(
                    '英雄数据',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MetaControls(filter, versions, compact: !wide),
                        IconButton(
                          tooltip: '刷新统计',
                          onPressed: desk.statistics.refresh,
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: QueryView<List<HeroSample>>(
                query: desk.api.heroStats(filter),
                refreshKey: version,
                builder: (context, data, _) =>
                    _body(desk, filter, data, version),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _body(
    AtlasState desk,
    MetaQuery filter,
    Snapshot<List<HeroSample>> data,
    int version,
  ) {
    final rows = orderHeroes(
      data.value.where((r) {
        final hero = desk.heroes[r.hero];
        if (hero == null && desk.heroes.isNotEmpty) return false;
        return _search.isEmpty || (hero?.matches(_search) ?? false);
      }),
      _order,
    );
    final chosen =
        rows.where((h) => h.hero == _hero).firstOrNull ?? rows.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          runSpacing: 5,
          children: [
            Text(
              '${periodLabel(filter)}  ·  ${filter.ranks.label}  ·  ${filter.mode.label}',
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
                final ranking = _ranking(
                  rows,
                  chosen,
                  filter,
                  wide: wide,
                  empty: data.value.isEmpty,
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
                              filter,
                              version: version,
                              key: ValueKey((chosen.hero, filter.key)),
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
  }

  Widget _ranking(
    List<HeroSample> rows,
    HeroSample? chosen,
    MetaQuery filter, {
    required bool wide,
    required bool empty,
  }) => LumaPanel(
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
    child: Expanded(
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('stats-filter'),
                  controller: _searchController,
                  decoration: const InputDecoration(
                    hintText: '筛选英雄',
                    isDense: true,
                    prefixIcon: Icon(Icons.search_rounded, size: 20),
                  ),
                  onChanged: (v) => setState(() => _search = v.trim()),
                ),
              ),
              const SizedBox(width: 10),
              DropdownButton<HeroOrder>(
                key: const Key('stats-order'),
                underline: const SizedBox.shrink(),
                value: _order,
                items: [
                  for (final order in HeroOrder.values)
                    DropdownMenuItem(value: order, child: Text(order.label)),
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
                ? Center(
                    child: SingleChildScrollView(
                      child: LumaStatus.empty(
                        title: empty ? '这个版本和段位暂无样本' : '没有符合条件的英雄',
                      ),
                    ),
                  )
                : ListView.builder(
                    key: ValueKey((_order, _search, filter.key)),
                    itemCount: rows.length,
                    itemBuilder: (context, index) {
                      final row = rows[index];
                      return HeroStanding(
                        row,
                        key: ValueKey('stats-hero-${row.hero}'),
                        index: index,
                        order: _order,
                        selected: wide && row == chosen,
                        onTap: () {
                          setState(() => _hero = row.hero);
                          if (!wide) {
                            openHeroStats(context, row, filter);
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
}

void openHeroStats(BuildContext context, HeroSample row, MetaQuery period) {
  final name = AtlasScope.read(context).heroName(row.hero);
  pushPage(
    context,
    PageRouteFrame(
      title:
          '$name · ${patchDate(period.period)}  ·  ${period.ranks.label}  ·  ${period.mode.label}',
      body: EquipmentStats(row, period),
    ),
  );
}
