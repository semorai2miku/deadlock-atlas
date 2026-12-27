import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/private_build.dart';
import 'package:luma/src/desk/game_labels.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// A single selection spans searches and filters. The order in which items
/// were picked is the initial purchase order.
class GuidePicker extends StatefulWidget {
  const GuidePicker({required this.catalog, required this.existing, super.key});

  final ItemCatalog catalog;
  final List<int> existing;

  @override
  State<GuidePicker> createState() => _GuidePickerState();
}

class _GuidePickerState extends State<GuidePicker> {
  final _selected = <int>{};
  final _scroll = ScrollController();
  late final _options = widget.catalog.shop
      .where((item) => item.inShop && !widget.existing.contains(item.id))
      .toList();
  var _category = '全部';
  var _term = '';

  void _filter({String? term, String? category}) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _term = term ?? _term;
      _category = category ?? _category;
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final visible = _options
        .where(
          (item) =>
              (_category == '全部' || item.category == _category) &&
              (_term.isEmpty || item.matches(_term)),
        )
        .toList();
    final gap = MediaQuery.sizeOf(context).width < 620 ? 12.0 : 22.0;
    final count = widget.existing.length + _selected.length;
    return Dialog(
      insetPadding: EdgeInsets.all(gap),
      constraints: const BoxConstraints(maxWidth: 780, maxHeight: 640),
      child: Padding(
        padding: EdgeInsets.all(gap),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(t.addItems, style: context.type.titleLarge),
                ),
                Text(t.shopCapacity(count), style: context.type.labelLarge),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('add-item-search'),
              autofocus: true,
              decoration: InputDecoration(
                hintText: t.itemHint,
                prefixIcon: const Icon(Icons.search_rounded),
              ),
              onChanged: (value) => _filter(term: value.trim()),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final lane in ['全部', '武器', '元灵', '活力'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        showCheckmark: false,
                        label: Text(t.categoryName(lane)),
                        selected: lane == _category,
                        onSelected: (_) => _filter(category: lane),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: visible.isEmpty
                  ? Center(child: Text(t.noMatchingItems))
                  : GridView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.only(right: 12, bottom: 8),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 125,
                            mainAxisExtent: 122,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                          ),
                      itemCount: visible.length,
                      itemBuilder: (context, index) {
                        final item = visible[index];
                        final checked = _selected.contains(item.id);
                        final enabled =
                            checked || count < PrivateBuild.maxGroupItems;
                        return Semantics(
                          selected: checked,
                          child: Material(
                            color: checked
                                ? context.colors.secondaryContainer
                                : context.luma.inset,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              key: ValueKey('pick-item-${item.id}'),
                              borderRadius: BorderRadius.circular(14),
                              onTap: enabled
                                  ? () => setState(() {
                                      if (!_selected.remove(item.id)) {
                                        _selected.add(item.id);
                                      }
                                    })
                                  : null,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        ItemIcon(item, size: 50),
                                        const SizedBox(height: 6),
                                        Text(
                                          item.name,
                                          textAlign: TextAlign.center,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: context.type.labelMedium,
                                        ),
                                        if (item.cost case final value?)
                                          Text(
                                            '$value',
                                            style: context.type.labelSmall
                                                ?.copyWith(
                                                  color: context.colors.primary,
                                                ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (checked)
                                    Positioned(
                                      top: 5,
                                      right: 5,
                                      child: CircleAvatar(
                                        radius: 11,
                                        backgroundColor: context.colors.primary,
                                        foregroundColor:
                                            context.colors.onPrimary,
                                        child: Text(
                                          '${_selected.toList().indexOf(item.id) + 1}',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(t.cancel),
                ),
                FilledButton(
                  key: const Key('apply-items'),
                  onPressed: _selected.isEmpty
                      ? null
                      : () => Navigator.pop(context, _selected.toList()),
                  child: Text(t.addSelection(_selected.length)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
