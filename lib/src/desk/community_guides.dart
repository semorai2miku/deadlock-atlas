import 'package:flutter/services.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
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
  final _search = TextEditingController();
  SampleWindow _period = SampleWindow();
  BuildOrder _order = BuildOrder.favorites;
  String _term = '';
  int _page = 0;
  int _revision = 0;
  static const _pageSize = 30;

  @override
  void didUpdateWidget(CommunityGuides oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hero != widget.hero) {
      _page = 0;
      _term = '';
      _search.clear();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _submit() => setState(() {
    _term = _search.text.trim();
    _page = 0;
  });

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final id = guideId(_term);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            HeroChoice(
              key: const Key('guide-hero'),
              value: widget.hero,
              ids: desk.heroes.keys.toList(),
              onChanged: (id) {
                if (id != null) desk.showBuilds(id);
              },
            ),
            SizedBox(
              width: 256,
              child: TextField(
                key: const Key('guide-search'),
                controller: _search,
                inputFormatters: [LengthLimitingTextInputFormatter(80)],
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  hintText: '方案名或出装 ID',
                  prefixIcon: IconButton(
                    tooltip: '搜索出装',
                    onPressed: _submit,
                    icon: const Icon(Icons.search_rounded, size: 20),
                  ),
                  suffixIcon: ValueListenableBuilder(
                    valueListenable: _search,
                    builder: (context, value, _) =>
                        value.text.isEmpty && _term.isEmpty
                        ? const SizedBox.shrink()
                        : IconButton(
                            tooltip: '清空出装搜索',
                            onPressed: () {
                              _search.clear();
                              _submit();
                            },
                            icon: const Icon(Icons.close_rounded, size: 17),
                          ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
            if (id == null) ...[
              PeriodChoice(
                _period,
                (p) => setState(() {
                  _period = p;
                  _page = 0;
                }),
              ),
              LumaSelect<BuildOrder>(
                key: const Key('guide-sort'),
                value: _order,
                width: 136,
                options: BuildOrder.values,
                label: (order) => order == BuildOrder.newest ? '最近更新' : '本周收藏',
                onChanged: (order) => setState(() {
                  _order = order;
                  _page = 0;
                }),
              ),
            ],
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
        SizedBox(height: context.luma.gap),
        Expanded(
          child: QueryView<List<Guide>>(
            query: desk.api.builds(
              widget.hero,
              period: _period,
              newest: _order == BuildOrder.newest,
              search: _term,
              start: _page * _pageSize,
            ),
            refreshKey: _revision,
            builder: (context, rows, _) => QueryView<ItemCatalog>(
              query: desk.api.items(),
              builder: (context, items, _) => _list(context, rows, items),
            ),
          ),
        ),
      ],
    );
  }

  Widget _list(
    BuildContext context,
    Snapshot<List<Guide>> rows,
    Snapshot<ItemCatalog> items,
  ) {
    final id = guideId(_term);
    final feed = recentGuides(
      rows.value,
      _period,
      _order,
      catalog: items.value,
      exactId: id,
    );
    final hasNext = id == null && rows.value.length >= _pageSize;
    return Column(
      children: [
        if (rows.refreshing || rows.failure != null) SyncLine(rows),
        if (items.failure != null) SyncLine(items),
        Expanded(
          child: feed.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    child: LumaStatus.empty(
                      title: id == null ? '没有符合条件的社区方案' : '找不到这个出装 ID',
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, box) {
                    final columns =
                        box.maxWidth >=
                            MediaQuery.textScalerOf(context).scale(870)
                        ? 2
                        : 1;
                    return ListView.separated(
                      key: ValueKey((
                        widget.hero,
                        _order,
                        _period.timestamp,
                        _term,
                        _page,
                      )),
                      padding: const EdgeInsets.only(bottom: 18),
                      separatorBuilder: (_, _) =>
                          SizedBox(height: context.luma.gap),
                      itemCount: (feed.length / columns).ceil(),
                      itemBuilder: (context, row) => Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var col = 0; col < columns; col++) ...[
                            if (col != 0) SizedBox(width: context.luma.gap),
                            Expanded(
                              child: switch (feed.elementAtOrNull(
                                row * columns + col,
                              )) {
                                final guide? => _BuildTile(
                                  guide,
                                  items.value,
                                  () => widget.onSelect(guide),
                                ),
                                null => const SizedBox.shrink(),
                              },
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
        ),
        if (_page > 0 || hasNext)
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              IconButton(
                tooltip: '上一页',
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: _page > 0 ? () => setState(() => _page--) : null,
              ),
              Text('${_page + 1}'),
              IconButton(
                tooltip: '下一页',
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: hasNext ? () => setState(() => _page++) : null,
              ),
            ],
          ),
      ],
    );
  }
}

class GuideIdButton extends StatelessWidget {
  const GuideIdButton(this.id, {this.original = false, super.key});
  final int id;
  final bool original;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    key: ValueKey('copy-guide-$id'),
    label: Text('${original ? '原方案 ' : ''}ID $id'),
    icon: const Icon(Icons.copy_rounded, size: 15),
    onPressed: () async {
      try {
        await Clipboard.setData(ClipboardData(text: '$id'));
        if (context.mounted) {
          notifyUser(
            context,
            original ? '已复制原方案 ID，个人修改需写入私人出装' : '已复制出装 ID，可在游戏的出装搜索框粘贴',
          );
        }
      } on PlatformException {
        if (context.mounted) notifyUser(context, '无法访问剪贴板');
      }
    },
  );
}

class _BuildTile extends StatelessWidget {
  const _BuildTile(this.guide, this.catalog, this.onTap);
  final Guide guide;
  final ItemCatalog catalog;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final updated = guide.updated;
    return LumaPanel(
      padding: EdgeInsets.zero,
      child: InkWell(
        key: ValueKey('community-guide-${guide.id}'),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(context.luma.padding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  HeroIcon(guide.hero, size: 38),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          guide.title.isEmpty ? '出装 #${guide.id}' : guide.title,
                          style: context.type.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${desk.heroName(guide.hero)}  ·  ${guide.sections.length} 组装备${updated == null ? '' : '  ·  ${dateText(updated, withYear: true)} 更新'}',
                          style: context.type.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (desk.library.find(guide.hero, guide.id) != null)
                    Icon(
                      Icons.bookmark_rounded,
                      size: 18,
                      color: context.colors.primary,
                    ),
                  const Icon(Icons.chevron_right_rounded, size: 20),
                ],
              ),
              const SizedBox(height: 14),
              for (final (i, part) in guide.sections.take(3).indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 74,
                        child: Tooltip(
                          message: part.name,
                          child: Text(
                            part.name.isEmpty ? '第 ${i + 1} 组' : part.name,
                            style: context.type.labelMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, box) {
                            final n = (box.maxWidth / 38).floor().clamp(0, 10);
                            final count = part.items.length > n
                                ? (n - 1).clamp(0, n)
                                : part.items.length;
                            return Row(
                              children: [
                                for (final id in part.items.take(count))
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: Tooltip(
                                      message: catalog.byId[id]?.name ?? '#$id',
                                      child: ItemIcon(
                                        catalog.byId[id],
                                        size: 32,
                                        radius: 7,
                                      ),
                                    ),
                                  ),
                                if (count < part.items.length)
                                  Flexible(
                                    child: Text(
                                      '+${part.items.length - count}',
                                      style: context.type.bodySmall,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              Divider(height: 14, color: context.luma.line),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.favorite_outline_rounded,
                        size: 16,
                        color: context.colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${amount(guide.favorites)} 周收藏',
                        style: context.type.bodySmall,
                      ),
                    ],
                  ),
                  GuideIdButton(guide.id),
                ],
              ),
            ],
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
                  ItemIcon(item, size: 41),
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
