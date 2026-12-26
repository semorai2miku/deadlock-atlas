import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/desk/attribute_grid.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

String itemSubtitle(ItemEntry item) => [
  item.category,
  if (item.kind == ItemKind.legendary)
    '乱斗传说'
  else if (item.kind == ItemKind.holiday)
    '节日限定'
  else if (item.variantOf != null)
    '临时状态'
  else if (item.tier != null)
    'T${item.tier}',
  if (item.cost != null) '${amount(item.cost)} 魂魄',
].join('  ·  ');

Future<void> showItem(
  BuildContext context,
  ItemEntry item, {
  ItemCatalog? catalog,
  ItemKind? kind,
}) => showDialog<void>(
  context: context,
  builder: (_) => _ItemDetails(item, catalog: catalog, kind: kind),
);

class _ItemDetails extends StatefulWidget {
  const _ItemDetails(this.item, {required this.catalog, required this.kind});
  final ItemEntry item;
  final ItemCatalog? catalog;
  final ItemKind? kind;
  @override
  State<_ItemDetails> createState() => _ItemDetailsState();
}

class _ItemDetailsState extends State<_ItemDetails> {
  late ItemKind? _mode = widget.kind;
  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final catalog = widget.catalog;
    final modes = [
      ?item.kind,
      if (item.enhanced.isNotEmpty) ItemKind.enhanced,
      if (item.corrupted.isNotEmpty) ItemKind.corrupted,
    ];
    final changes = switch (_mode) {
      ItemKind.enhanced => item.enhanced,
      ItemKind.corrupted => item.corrupted,
      _ => const <PropertyLine>[],
    };
    final components = [
      if (catalog != null)
        for (final name in item.components) ?catalog.byName[name],
    ];
    final next = catalog?.upgradesTo(item.key).toList() ?? const <ItemEntry>[];
    final states =
        catalog?.variantsOf(item.key).toList() ?? const <ItemEntry>[];
    final original = catalog?.byName[item.variantOf];
    return LumaDetailDialog(
      title: Row(
        children: [
          AtlasImage(item.image, label: item.name, size: 56, radius: 14),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name),
                Text(itemSubtitle(item), style: context.type.bodySmall),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 580,
        child: SelectionArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (item.translated)
                Text(
                  '中文暂译  ·  ${item.key.replaceFirst('upgrade_', '').replaceAll('_', ' ')}',
                  style: context.type.bodySmall,
                ),
              if (item.kind == ItemKind.holiday)
                const Text('经纪商节日限定，开放时间及随机代价以游戏为准。'),
              if (item.kind == ItemKind.legendary)
                const Text('街头乱斗专属，不在普通商店出售。'),
              if (item.kind == null &&
                  !item.isAbility &&
                  item.variantOf == null)
                const Text('该物品未列入当前可选目录，保留历史记录供查阅。'),
              if (modes.length > 1) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final mode in modes)
                      ChoiceChip(
                        label: Text(mode == item.kind ? '基础' : mode.title),
                        selected: (_mode ?? item.kind) == mode,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _mode = mode),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
              if (changes.isNotEmpty) ...[
                Text(
                  _mode == ItemKind.enhanced ? '增强后的数值' : '异化后的数值',
                  style: context.type.titleSmall,
                ),
                const SizedBox(height: 8),
                AttributeGrid(changes, minWidth: 181),
                if (_mode == ItemKind.corrupted) ...[
                  const SizedBox(height: 8),
                  Text(
                    '这里只列出固定属性变化。随机负面效果取决于实际抽取结果。',
                    style: context.type.bodySmall,
                  ),
                ],
                const SizedBox(height: 16),
              ],
              if (item.description.isNotEmpty || item.effects.isNotEmpty) ...[
                if (!item.isAbility)
                  Text(
                    item.active ? '主动效果' : '装备效果',
                    style: context.type.titleSmall,
                  ),
                for (final text in {item.description, ...item.effects})
                  if (text.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        text,
                        style: context.type.bodyLarge?.copyWith(height: 1.6),
                      ),
                    ),
                const SizedBox(height: 16),
              ],
              if (item.stats.isNotEmpty) ...[
                Text('基础属性', style: context.type.titleSmall),
                const SizedBox(height: 8),
                AttributeGrid(item.stats),
              ] else if (item.description.isEmpty &&
                  item.effects.isEmpty &&
                  changes.isEmpty)
                const Text('当前资料尚未提供属性说明。'),
              if (components.isNotEmpty)
                _Relations('合成材料', components, catalog!),
              if (next.isNotEmpty) _Relations('可升级为', next, catalog!),
              if (states.isNotEmpty) _Relations('相关状态', states, catalog!),
              if (original != null) _Relations('来源物品', [original], catalog!),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}

class _Relations extends StatelessWidget {
  const _Relations(this.title, this.entries, this.catalog);
  final String title;
  final List<ItemEntry> entries;
  final ItemCatalog catalog;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 18),
      Text(title, style: context.type.titleSmall),
      const SizedBox(height: 9),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final item in entries)
            ActionChip(
              avatar: AtlasImage(
                item.image,
                label: item.name,
                size: 22,
                radius: 6,
              ),
              label: Text(item.name),
              onPressed: () => showItem(context, item, catalog: catalog),
            ),
        ],
      ),
    ],
  );
}
