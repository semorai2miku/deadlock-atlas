import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/item_shelf.dart';
import 'package:luma/src/deadlock/query.dart';
import 'package:luma/src/desk/game_labels.dart';
import 'package:luma/src/desk/item_board.dart';
import 'package:luma/src/desk/item_details.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class ItemBrowser extends StatelessWidget {
  const ItemBrowser({super.key});

  @override
  Widget build(BuildContext context) => QueryView<ItemCatalog>(
    query: AtlasScope.of(context).api.items(),
    builder: (context, snapshot, refresh) => _Browser(snapshot, refresh),
  );
}

class _Browser extends StatefulWidget {
  const _Browser(this.data, this.refresh);
  final Snapshot<ItemCatalog> data;
  final VoidCallback refresh;
  @override
  State<_Browser> createState() => _BrowserState();
}

class _BrowserState extends State<_Browser> {
  final _text = TextEditingController();
  ItemKind _kind = ItemKind.standard;
  int _tier = 0;
  String? _category;
  bool _searching = false;
  int? _selected;
  int? _highlight;
  int _selection = 0;

  void _open(ItemEntry item) => setState(() {
    _selected = _highlight = item.id;
    _selection++;
  });

  void _close() => setState(() {
    _selected = _highlight = null;
  });

  String get _search => _text.text.trim();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _selectKind(ItemKind kind) => setState(() {
    _selected = _highlight = null;
    _kind = kind;
    _tier = 0;
    _category = null;
  });

  Widget _searchBox({bool small = false}) => TextField(
    key: const Key('item-search'),
    controller: _text,
    autofocus: small,
    onChanged: (_) => setState(() {}),
    decoration: InputDecoration(
      hintText: context.l10n.itemHint,
      hintStyle: context.type.bodySmall?.copyWith(
        color: context.colors.onSurfaceVariant,
        fontSize: 13,
      ),
      prefixIcon: const Icon(Icons.search_rounded, size: 19),
      prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 42),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      suffixIcon: !small && _text.text.isEmpty
          ? null
          : IconButton(
              tooltip: context.l10n.clearInput,
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: () => setState(() {
                _text.clear();
                _searching = false;
              }),
            ),
    ),
  );

  Widget _toolbar(int count, List<int> tiers) {
    final data = widget.data;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final sync = dateText(data.checkedAt);
    final refresh = IconButton(
      tooltip: data.failure == null
          ? context.l10n.refreshItems(sync)
          : context.l10n.tapRetry(messageFor(context, data.failure)),
      icon: Icon(
        data.failure == null ? Icons.refresh_rounded : Icons.cloud_off_outlined,
        size: 20,
      ),
      onPressed: data.refreshing ? null : widget.refresh,
    );
    return LumaResponsive(
      select: (width) =>
          (tabs: width >= 875, small: width < 548, tiny: width < 325),
      builder: (layout) {
        if (layout.small && (_searching || _text.text.isNotEmpty)) {
          return _searchBox(small: true);
        }
        return Row(
          children: [
            if (layout.small)
              IconButton(
                tooltip: context.l10n.searchItems,
                icon: const Icon(Icons.search_rounded, size: 20),
                onPressed: () => setState(() => _searching = true),
              )
            else ...[
              Expanded(child: _searchBox()),
              const SizedBox(width: 12),
            ],
            if (layout.tabs)
              for (final kind in ItemKind.values)
                SizedBox(
                  width: 96 * scale,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(context.l10n.itemKind(kind), maxLines: 1),
                      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                      selected: _kind == kind,
                      showCheckmark: false,
                      onSelected: (_) => _selectKind(kind),
                    ),
                  ),
                )
            else
              Flexible(
                flex: layout.small ? 1 : 0,
                child: LumaSelect<ItemKind>(
                  key: const Key('item-kind'),
                  value: _kind,
                  options: ItemKind.values,
                  label: context.l10n.itemKind,
                  onChanged: _selectKind,
                  width: 128,
                ),
              ),
            // 切换到只有一个阶级的类别时保留控件位置，避免搜索框伸缩。
            if (!layout.small || tiers.length > 1) ...[
              const SizedBox(width: 8),
              Flexible(
                flex: layout.small ? 1 : 0,
                child: LumaSelect<int>(
                  key: const Key('item-tier'),
                  value: _tier,
                  options: tiers.length > 1 ? [0, ...tiers] : const [],
                  label: (tier) => tier == 0 ? context.l10n.allTiers : 'T$tier',
                  onChanged: (tier) => setState(() => _tier = tier),
                  width: 112,
                  accent: _tier != 0,
                ),
              ),
            ],
            if (layout.small)
              const SizedBox(width: 2)
            else ...[
              const SizedBox(width: 12),
              SizedBox(
                width: 56 * scale,
                child: Text(
                  context.l10n.itemsCount(count),
                  textAlign: TextAlign.end,
                  style: context.type.bodySmall,
                  maxLines: 1,
                ),
              ),
            ],
            if (!layout.tiny || data.failure != null) refresh,
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalog = widget.data.value;
    final items = catalog.ofKind(_kind);
    final tiers = items.map((v) => v.tier).whereType<int>().toSet().toList()
      ..sort();
    final shelf = ItemShelf(
      items,
      search: _search,
      tier: _tier,
      wikiMatches:
          AtlasScope.read(context).api.wiki?.search(_search) ?? const {},
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _toolbar(shelf.count(_category), tiers),
        SizedBox(height: context.luma.gap),
        Expanded(
          child: LumaResponsive(
            select: (width) => width >= 836,
            builder: (split) {
              final item = catalog.byId[_selected];
              final board = SelectionArea(
                child: ItemBoard(
                  shelf: shelf,
                  catalog: catalog,
                  kind: _kind,
                  category: _category,
                  selectedId: _highlight,
                  onSelect: split ? _open : null,
                  scrollKey: ValueKey((_kind, _tier, _category, _search)),
                  onCategory: (category) => setState(() {
                    _category = _category == category ? null : category;
                  }),
                ),
              );
              final panel = item == null
                  ? null
                  : ItemDetails(
                      key: ValueKey((_selection, catalog)),
                      item,
                      catalog: catalog,
                      kind: _kind,
                      onClose: _close,
                      onVisit: (id) => setState(() => _highlight = id),
                    );
              if (!split) return panel ?? board;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: board),
                  if (panel != null) ...[
                    SizedBox(width: context.luma.gap),
                    SizedBox(
                      width: MediaQuery.textScalerOf(context).scale(398),
                      child: panel,
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
