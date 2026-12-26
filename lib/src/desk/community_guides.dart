import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/deadlock/query.dart';
import 'package:luma/src/desk/sample_widgets.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

class CommunityGuides extends StatefulWidget {
  const CommunityGuides({
    required this.hero,
    required this.onSelect,
    super.key,
  });
  final int hero;
  final ValueChanged<Guide> onSelect;

  @override
  State<CommunityGuides> createState() => _CommunityGuidesState();
}

class _CommunityGuidesState extends State<CommunityGuides> {
  SampleWindow _period = SampleWindow();
  BuildOrder _order = BuildOrder.popular;
  bool _highRank = false;
  int _revision = 0;

  @override
  Widget build(BuildContext context) {
    final api = AtlasScope.read(context).api;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 18,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PeriodChoice(_period, (value) => setState(() => _period = value)),
            DropdownButton<BuildOrder>(
              underline: const SizedBox.shrink(),
              value: _order,
              items: const [
                DropdownMenuItem(
                  value: BuildOrder.popular,
                  child: Text('实战场次优先'),
                ),
                DropdownMenuItem(value: BuildOrder.newest, child: Text('最近更新')),
                DropdownMenuItem(
                  value: BuildOrder.favorites,
                  child: Text('每周收藏'),
                ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _order = value);
              },
            ),
            Tooltip(
              message: '对局平均段位至少为幽虚影 I，且该方案至少收录 5 场',
              child: FilterChip(
                label: const Text('高分局'),
                selected: _highRank,
                onSelected: (value) => setState(() => _highRank = value),
              ),
            ),
            IconButton(
              tooltip: '刷新社区方案',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: () => setState(() {
                _revision++;
                _period = SampleWindow(days: _period.days);
              }),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Expanded(
          child: QueryView<List<Guide>>(
            query: api.builds(
              widget.hero,
              period: _period,
              newest: _order == BuildOrder.newest,
            ),
            refreshKey: _revision,
            builder: (context, guides, _) => QueryView<ItemCatalog>(
              query: api.items(),
              builder: (context, items, _) => QueryView<Map<int, Results>>(
                query: api.buildStats(
                  widget.hero,
                  _period,
                  highRank: _highRank,
                ),
                refreshKey: _revision,
                builder: (context, stats, _) =>
                    _list(guides, items, stats: stats),
                fallback: (context, error, retry) {
                  if (_highRank) {
                    if (error == null) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    return Center(
                      child: SingleChildScrollView(
                        child: LumaStatus.failure(
                          title: '暂时无法核实高分局场次',
                          message: messageFor(error),
                          retry: retry,
                        ),
                      ),
                    );
                  }
                  return _list(
                    guides,
                    items,
                    pending: error == null,
                    error: error,
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _list(
    Snapshot<List<Guide>> guides,
    Snapshot<ItemCatalog> items, {
    Snapshot<Map<int, Results>>? stats,
    bool pending = false,
    Object? error,
  }) {
    final feed = recentGuides(
      guides.value,
      stats?.value ?? const {},
      _period,
      _order,
      catalog: items.value,
    ).where((r) => !_highRank || (r.sample?.total ?? 0) >= 5).toList();
    return ListView.builder(
      key: ValueKey((widget.hero, _order, _highRank, _period.days)),
      itemCount: feed.length + 1,
      padding: const EdgeInsets.only(bottom: 20),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 6),
                Text(
                  _highRank
                      ? '平均段位 ≥ 幽虚影 I  ·  仅显示至少有 5 场记录的方案'
                      : '仅展示时间范围内更新的方案。实战数据按出装 ID 统计，可能包括旧版使用记录。',
                  style: context.type.bodySmall,
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(
                      '${feed.length} 份方案  ·  ${_order == BuildOrder.newest ? '最新发布或修改' : '近期周收藏前 30'}',
                      style: context.type.labelLarge,
                    ),
                    SyncLine(guides),
                  ],
                ),
                if (pending) const LinearProgressIndicator(),
                if (error != null)
                  Text('实战数据暂不可用，仍可查看近期更新的方案。', style: context.type.bodySmall),
                if (stats?.failure != null) SyncLine(stats!),
                if (items.failure != null) SyncLine(items),
                if (feed.isEmpty)
                  LumaStatus.empty(
                    title: '当前范围内没有符合条件的出装',
                    message: _period.days == 7
                        ? '可以扩大到近 30 天或更换英雄。'
                        : '可以更换英雄或取消高分局筛选。',
                  ),
              ],
            ),
          );
        }
        final row = feed[index - 1];
        return _BuildTile(
          row,
          items.value,
          onTap: () => widget.onSelect(row.guide),
        );
      },
    );
  }
}

class _BuildTile extends StatelessWidget {
  const _BuildTile(this.row, this.items, {required this.onTap});
  final RankedGuide row;
  final ItemCatalog items;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final guide = row.guide;
    final stats = row.sample;
    final desk = AtlasScope.of(context);
    final first = guide.sections.expand((s) => s.items).toSet().take(6);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LumaPanel(
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.all(context.luma.padding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        guide.title.isEmpty ? '出装 #${guide.id}' : guide.title,
                        style: context.type.titleMedium,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (desk.library.find(guide.hero, guide.id) != null)
                      Icon(
                        Icons.bookmark_rounded,
                        color: context.colors.primary,
                        size: 20,
                      ),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${dateText(guide.updated!, withYear: true)} 更新  ·  ${amount(guide.favorites)} 周收藏  ·  ${guide.sections.length} 组装备',
                  style: context.type.bodySmall,
                ),
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 18,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Wrap(
                      spacing: 7,
                      runSpacing: 5,
                      children: [
                        for (final id in first)
                          if (items.byId[id] case final item?)
                            Tooltip(
                              message: item.name,
                              child: AtlasImage(
                                item.image,
                                label: item.name,
                                size: 34,
                              ),
                            ),
                      ],
                    ),
                    Text(
                      stats == null
                          ? '暂无足够实战样本'
                          : '${amount(stats.total)} 场  ·  胜率 ${stats.percentage}',
                      style: stats == null
                          ? context.type.bodySmall
                          : context.type.titleSmall?.copyWith(
                              color: context.colors.primary,
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class GuideSkills extends StatelessWidget {
  const GuideSkills(this.guide, this.items, {super.key});
  final SavedGuide guide;
  final ItemCatalog items;
  @override
  Widget build(BuildContext context) {
    final skills = AtlasScope.of(context).heroes[guide.hero]?.skills ?? [];
    Widget steps(List<int> ids) => Wrap(
      spacing: 7,
      runSpacing: 7,
      children: [
        for (final (order, id) in ids.indexed)
          if (items.byId[id] case final item?)
            Tooltip(
              message: '第 ${order + 1} 步 · ${item.name}',
              child: Stack(
                children: [
                  AtlasImage(item.image, size: 41, label: item.name),
                  if (skills.contains(item.key))
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.colors.primaryContainer,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Text(
                            '${skills.indexOf(item.key) + 1}',
                            style: context.type.labelSmall?.copyWith(
                              color: context.colors.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
      ],
    );
    return LumaPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (guide.unlocks.isNotEmpty) ...[
            Text('技能解锁', style: context.type.titleSmall),
            const SizedBox(height: 8),
            steps(guide.unlocks),
          ],
          if (guide.levels.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('升级顺序', style: context.type.titleSmall),
            const SizedBox(height: 8),
            steps(guide.levels),
          ],
        ],
      ),
    );
  }
}
