import 'dart:math';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/desk/lesson/elements.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class EquipmentExample extends StatefulWidget {
  const EquipmentExample(this.catalog, {required this.enhanced, super.key});
  final ItemCatalog catalog;
  final bool enhanced;
  @override
  State<EquipmentExample> createState() => _EquipmentExampleState();
}

class _EquipmentExampleState extends State<EquipmentExample> {
  String? _item;
  final _owned = <String>{};
  @override
  Widget build(BuildContext context) {
    final catalog = widget.catalog;
    final list = widget.enhanced
        ? catalog.ofKind(ItemKind.enhanced).toList()
        : catalog.shop
              .where(
                (e) =>
                    e.cost != null &&
                    e.components.isNotEmpty &&
                    e.components.every(
                      (id) => catalog.byName[id]?.cost != null,
                    ),
              )
              .toList();
    if (list.isEmpty) return const SizedBox.shrink();
    final item =
        list.where((e) => e.key == _item).firstOrNull ??
        list
            .where(
              (e) => widget.enhanced
                  ? e.enhanced.length == 3
                  : e.cost == 3200 &&
                        catalog.byName[e.components.first]?.cost == 800,
            )
            .firstOrNull ??
        list.first;
    final t = context.l10n;
    final parts = [for (final id in item.components) ?catalog.byName[id]];
    final owned = parts
        .where((p) => _owned.contains(p.key))
        .fold(0, (n, e) => n + (e.cost ?? 0));
    final cost = item.cost ?? 0;
    return ExamplePanel(
      title: widget.enhanced ? t.wikiCompareVariant : t.components,
      children: [
        LumaSelect<ItemEntry>(
          key: const Key('wiki-equipment-choice'),
          value: item,
          options: list,
          label: (e) => e.name,
          leading: (e) => ItemIcon(e, size: 27, radius: 7),
          searchHint: t.searchItems,
          matches: (e, term) => e.matches(term),
          width: 294,
          menuWidth: 314,
          onChanged: (e) => setState(() {
            _item = e.key;
            _owned.clear();
          }),
        ),
        const SizedBox(height: 14),
        if (widget.enhanced)
          for (final line in item.enhanced)
            ExampleResult(line.label, line.value)
        else ...[
          ExampleResult(t.wikiPrice, amount(cost)),
          const Divider(height: 18),
          Text(t.wikiOwned, style: context.type.labelLarge),
          for (final part in parts)
            CheckboxListTile(
              key: ValueKey('owned-${part.key}'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              secondary: ItemIcon(part, size: 32),
              title: Text(part.name),
              subtitle: Text(amount(part.cost)),
              value: _owned.contains(part.key),
              onChanged: (checked) => setState(() {
                if (checked == true) {
                  _owned.add(part.key);
                } else {
                  _owned.remove(part.key);
                }
              }),
            ),
          const Divider(height: 18),
          ExampleResult(
            t.wikiCostLeft,
            amount(max(0, cost - owned)),
            featured: true,
            key: const Key('wiki-upgrade-cost'),
          ),
        ],
      ],
    );
  }
}
