import 'dart:async';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/desk/hero_details.dart';
import 'package:luma/src/desk/item_details.dart';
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
  ItemKind _kind = ItemKind.standard;
  int _tier = 0;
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
          _items ? '物品图鉴' : '英雄图鉴',
          trailing: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('英雄')),
              ButtonSegment(value: true, label: Text('物品')),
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
            hintText: _items ? '搜索物品、属性或内部名' : '搜索英雄名称或拼音',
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
                final catalog = snapshot.value;
                final list = catalog
                    .ofKind(_kind)
                    .where(
                      (item) =>
                          item.matches(_filter) &&
                          (_type == '全部' || item.category == _type) &&
                          (_tier == 0 || item.tier == _tier),
                    )
                    .toList();
                void choose(ItemKind value) => setState(() {
                  _kind = value;
                  _tier = 0;
                });
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LumaResponsive(
                      select: (width) => width >= 730,
                      builder: (wide) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (wide)
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                for (final kind in ItemKind.values)
                                  ChoiceChip(
                                    label: Text(kind.title),
                                    showCheckmark: false,
                                    selected: _kind == kind,
                                    onSelected: (_) => choose(kind),
                                  ),
                              ],
                            ),
                          Row(
                            children: [
                              Expanded(
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      if (!wide) ...[
                                        DropdownButton<ItemKind>(
                                          key: const Key('item-kind'),
                                          value: _kind,
                                          underline: const SizedBox.shrink(),
                                          items: [
                                            for (final kind in ItemKind.values)
                                              DropdownMenuItem(
                                                value: kind,
                                                child: Text(kind.title),
                                              ),
                                          ],
                                          onChanged: (v) {
                                            if (v != null) choose(v);
                                          },
                                        ),
                                        const SizedBox(width: 12),
                                      ],
                                      DropdownButton<String>(
                                        value: _type,
                                        underline: const SizedBox.shrink(),
                                        items: [
                                          for (final type in [
                                            '全部',
                                            '武器',
                                            '活力',
                                            '元灵',
                                          ])
                                            DropdownMenuItem(
                                              value: type,
                                              child: Text(
                                                type == '全部' ? '全部类型' : type,
                                              ),
                                            ),
                                        ],
                                        onChanged: (value) {
                                          if (value != null) {
                                            setState(() => _type = value);
                                          }
                                        },
                                      ),
                                      const SizedBox(width: 14),
                                      if (_kind != ItemKind.legendary)
                                        DropdownButton<int>(
                                          value: _tier,
                                          underline: const SizedBox.shrink(),
                                          items: [
                                            const DropdownMenuItem(
                                              value: 0,
                                              child: Text('全部阶级'),
                                            ),
                                            for (
                                              var tier = 1;
                                              tier <=
                                                  (_kind == ItemKind.enhanced
                                                      ? 5
                                                      : 4);
                                              tier++
                                            )
                                              DropdownMenuItem(
                                                value: tier,
                                                child: Text('T$tier'),
                                              ),
                                          ],
                                          onChanged: (value) {
                                            if (value != null) {
                                              setState(() => _tier = value);
                                            }
                                          },
                                        ),
                                      const SizedBox(width: 16),
                                      Text(
                                        '${list.length} 件',
                                        style: context.type.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (wide) SyncLine(snapshot),
                              IconButton(
                                onPressed: snapshot.refreshing ? null : refresh,
                                tooltip: '刷新物品',
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: list.isEmpty
                          ? const Center(child: Text('没有匹配的物品'))
                          : _CatalogGrid(
                              key: ValueKey((_filter, _kind, _tier, _type)),
                              count: list.length,
                              buildTile: (context, index) => ItemTile(
                                list[index],
                                catalog: catalog,
                                kind: _kind,
                              ),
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
                        onTap: () => pushPage(context, HeroDetails(hero)),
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
  const _CatalogGrid({required this.count, required this.buildTile, super.key});
  final int count;
  final IndexedWidgetBuilder buildTile;
  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LumaResponsive(
      select: (width) => (width / 250).floor().clamp(1, 5),
      builder: (columns) {
        return GridView.builder(
          padding: const EdgeInsets.only(bottom: 24),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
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
  const ItemTile(
    this.item, {
    required this.catalog,
    required this.kind,
    super.key,
  });
  final ItemEntry item;
  final ItemCatalog catalog;
  final ItemKind kind;
  @override
  Widget build(BuildContext context) => _GridButton(
    leading: ItemIcon(item, size: 51, radius: 12),
    title: item.name,
    subtitle: switch (kind) {
      ItemKind.enhanced => '${item.category}  ·  ${item.enhanced.length} 项增强',
      ItemKind.corrupted => '${item.category}  ·  ${item.corrupted.length} 项异化',
      _ => itemSubtitle(item),
    },
    onTap: () => showItem(context, item, catalog: catalog, kind: kind),
  );
}
