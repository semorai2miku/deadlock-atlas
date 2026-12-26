import 'dart:async';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key});
  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  bool _items = false;
  String _filter = '';
  String _type = '全部';
  final _text = TextEditingController();
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final heroes = desk.heroes.values.where((e) => e.matches(_filter)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHead(
          '英雄图鉴',
          trailing: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('英雄')),
              ButtonSegment(value: true, label: Text('装备')),
            ],
            selected: {_items},
            onSelectionChanged: (selected) => setState(() {
              _items = selected.first;
              _filter = '';
              _text.clear();
            }),
          ),
        ),
        TextField(
          controller: _text,
          onChanged: (value) => setState(() => _filter = value.trim()),
          decoration: InputDecoration(
            hintText: _items ? '搜索装备名称' : '搜索英雄名称或拼音',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _text.text.isEmpty
                ? null
                : IconButton(
                    tooltip: '清空',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => setState(() {
                      _text.clear();
                      _filter = '';
                    }),
                  ),
          ),
        ),
        SizedBox(height: context.luma.gap),
        if (_items)
          Expanded(
            child: QueryView<ItemCatalog>(
              query: desk.api.items(),
              builder: (context, snapshot, refresh) {
                final list = snapshot.value.shop
                    .where(
                      (v) =>
                          v.name.contains(_filter) &&
                          (_type == '全部' || _type == v.category),
                    )
                    .toList();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final type in ['全部', '武器', '活力', '元灵'])
                          ChoiceChip(
                            label: Text(type),
                            selected: type == _type,
                            onSelected: (_) => setState(() => _type = type),
                          ),
                        IconButton(
                          onPressed: refresh,
                          tooltip: '刷新装备',
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                      ],
                    ),
                    if (snapshot.failure != null) SyncLine(snapshot),
                    const SizedBox(height: 12),
                    Expanded(
                      child: list.isEmpty
                          ? const Center(child: Text('没有匹配的装备'))
                          : _CatalogGrid(
                              count: list.length,
                              buildTile: (context, index) =>
                                  ItemTile(list[index]),
                            ),
                    ),
                  ],
                );
              },
            ),
          )
        else if (desk.heroes.isEmpty)
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: desk.loadingHeroes
                    ? const LumaStatus.loading()
                    : LumaStatus.failure(
                        title: '无法获取英雄图鉴',
                        retry: () => unawaited(desk.loadHeroes()),
                      ),
              ),
            ),
          )
        else ...[
          if (desk.heroError)
            TextButton.icon(
              onPressed: desk.loadHeroes,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('正在显示本地资料，重试更新'),
            ),
          Expanded(
            child: heroes.isEmpty
                ? const Center(child: Text('没有匹配的英雄'))
                : _CatalogGrid(
                    count: heroes.length,
                    buildTile: (context, index) {
                      final hero = heroes[index];
                      return _GridButton(
                        leading: AtlasImage(
                          hero.icon,
                          size: 58,
                          label: hero.name,
                          radius: 14,
                        ),
                        title: hero.name,
                        subtitle: hero.role,
                        onTap: () => pushPage(context, _HeroDetails(hero)),
                      );
                    },
                  ),
          ),
        ],
      ],
    );
  }
}

class _CatalogGrid extends StatelessWidget {
  const _CatalogGrid({required this.count, required this.buildTile});
  final int count;
  final IndexedWidgetBuilder buildTile;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      return GridView.builder(
        padding: const EdgeInsets.only(bottom: 24),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: (bounds.maxWidth / (250 * scale)).floor().clamp(1, 5),
          mainAxisExtent: 100 * scale.clamp(1, 2),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: count,
        itemBuilder: buildTile,
      );
    },
  );
}

class _GridButton extends StatelessWidget {
  const _GridButton({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final Widget leading;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: context.luma.panel,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: context.type.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: context.type.bodySmall,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class ItemTile extends StatelessWidget {
  const ItemTile(this.item, {super.key});
  final ItemEntry item;
  @override
  Widget build(BuildContext context) => _GridButton(
    leading: AtlasImage(item.image, label: item.name, size: 48, radius: 12),
    title: item.name,
    subtitle: '${item.category}   ·   ${item.cost ?? '—'} 魂魄',
    onTap: () => showItem(context, item),
  );
}

void showItem(BuildContext context, ItemEntry item) {
  unawaited(
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            AtlasImage(item.image, label: item.name, size: 46),
            const SizedBox(width: 12),
            Expanded(child: Text(item.name)),
          ],
        ),
        content: SizedBox(
          width: 410,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${item.category}   ·   ${item.cost ?? '—'} 魂魄',
                  style: ctx.type.titleSmall,
                ),
                const SizedBox(height: 12),
                SelectableText(
                  item.description.isEmpty ? '当前版本暂无文字说明' : item.description,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
        ],
      ),
    ),
  );
}

class _HeroDetails extends StatelessWidget {
  const _HeroDetails(this.hero);
  final HeroEntry hero;
  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    return PageRouteFrame(
      title: hero.name,
      action: FilledButton.icon(
        icon: const Icon(Icons.layers_outlined),
        label: const Text('查看出装'),
        onPressed: () {
          Navigator.pop(context);
          desk.showBuilds(hero.id);
        },
      ),
      body: ReadingPage(
        children: [
          LumaPanel(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AtlasImage(
                  hero.card ?? hero.icon,
                  size: MediaQuery.sizeOf(context).width < 600 ? 68 : 124,
                  radius: 17,
                  label: hero.name,
                ),
                SizedBox(width: context.luma.gap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hero.role.isEmpty ? hero.name : hero.role,
                        style: context.type.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      Text(hero.description, style: context.type.bodyLarge),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: context.luma.gap),
          QueryView<ItemCatalog>(
            query: desk.api.items(),
            builder: (context, data, refresh) => LumaPanel(
              title: '英雄技能',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hero.skills.isEmpty) const Text('暂未收录技能资料'),
                  LumaGroup(
                    children: [
                      for (final key in hero.skills)
                        if (data.value.byName[key] case final item?)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AtlasImage(
                                  item.image,
                                  size: 48,
                                  label: item.name,
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.name,
                                        style: context.type.titleMedium,
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        item.description.isEmpty
                                            ? '暂未收录说明'
                                            : item.description,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          const Text('当前版本暂无该技能资料'),
                    ],
                  ),
                  SyncLine(data),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
