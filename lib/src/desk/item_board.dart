import 'dart:math' as math;

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/item_shelf.dart';
import 'package:luma/src/desk/game_labels.dart';
import 'package:luma/src/desk/item_details.dart';
import 'package:luma/src/desk/item_visuals.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

const _maxIconSize = 86.0;

/// 各列共用价格行和滚动位置。按整行惰性构建，拖动窗口时只在列数改变时重新分行。
class ItemBoard extends StatelessWidget {
  const ItemBoard({
    required this.shelf,
    required this.catalog,
    required this.kind,
    required this.category,
    required this.onCategory,
    required this.scrollKey,
    this.onSelect,
    this.selectedId,
    super.key,
  });
  final ItemShelf shelf;
  final ItemCatalog catalog;
  final ItemKind kind;
  final String? category;
  final ValueChanged<String> onCategory;
  final Key scrollKey;
  final ValueChanged<ItemEntry>? onSelect;
  final int? selectedId;

  @override
  Widget build(BuildContext context) {
    final lanes = shelf.lanes;
    final selected = category;
    final visible = selected == null ? lanes : [selected];
    return LumaPanel(
      padding: EdgeInsets.zero,
      child: Expanded(
        child: Column(
          children: [
            _CategoryBar(lanes, shelf, selected, onCategory),
            Divider(height: 1, color: context.luma.line.withValues(alpha: .6)),
            Expanded(
              child: shelf.count(selected) == 0
                  ? Center(child: Text(context.l10n.noMatchingItems))
                  : LumaResponsive(
                      select: (width) {
                        final lane = (width - 24) / visible.length - 12;
                        // 并排时每栏最多四件，宽窗优先放大图标和名称。
                        final slots = visible.length == 1
                            ? (lane / 94).floor().clamp(1, 14)
                            : (lane / 69).floor().clamp(1, 4);
                        final icon = switch (lane / slots) {
                          >= 106 => _maxIconSize,
                          >= 96 => 78.0,
                          >= 86 => 68.0,
                          >= 78 => 62.0,
                          _ => 54.0,
                        };
                        return (slots, icon);
                      },
                      builder: (layout) =>
                          _rows(context, visible, layout.$1, layout.$2),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _rows(
    BuildContext context,
    List<String> visible,
    int slots,
    double icon,
  ) {
    final rows = <({ItemBand band, int index})>[];
    for (final band in shelf.bands) {
      final longest = visible
          .map((c) => shelf.items(band, c).length)
          .reduce(math.max);
      if (longest == 0) continue;
      rows.add((band: band, index: -1));
      for (var i = 0; i < longest; i += slots) {
        rows.add((band: band, index: i));
      }
    }
    return ListView.builder(
      key: scrollKey,
      padding: EdgeInsets.fromLTRB(
        12,
        0,
        12,
        20 + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final (:band, index: offset) = rows[index];
        if (offset == -1) return _BandHeading(band);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final lane in visible)
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: lane == visible.first
                        ? null
                        : Border(
                            left: BorderSide(
                              color: context.luma.line.withValues(alpha: .52),
                            ),
                          ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    child: Row(
                      children: [
                        for (var i = 0; i < slots; i++)
                          Expanded(
                            child: switch (shelf
                                .items(band, lane)
                                .elementAtOrNull(offset + i)) {
                              final item? => _Tile(
                                item,
                                icon,
                                active: selectedId == item.id,
                                onTap: onSelect != null
                                    ? () => onSelect!(item)
                                    : () => showItem(
                                        context,
                                        item,
                                        catalog: catalog,
                                        kind: kind,
                                      ),
                              ),
                              null => const SizedBox.shrink(),
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CategoryBar extends StatelessWidget {
  const _CategoryBar(this.lanes, this.shelf, this.selected, this.onSelect);
  final List<String> lanes;
  final ItemShelf shelf;
  final String? selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) => LumaResponsive(
    select: (width) => width >= lanes.length * 130,
    builder: (wide) => Row(
      children: [
        for (final lane in lanes)
          Expanded(child: _category(context, lane, wide)),
      ],
    ),
  );

  Widget _category(BuildContext context, String lane, bool wide) {
    final active = selected == lane;
    final color = itemTone(context, lane);
    return Semantics(
      selected: active,
      button: true,
      child: Tooltip(
        message: active
            ? context.l10n.showAllCategories
            : context.l10n.onlyShow(context.l10n.categoryName(lane)),
        child: Material(
          color: color.withValues(alpha: active ? .16 : .035),
          child: InkWell(
            key: ValueKey('item-lane-$lane'),
            onTap: () => onSelect(lane),
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: wide ? 13 : 10,
                horizontal: 4,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      active
                          ? Icons.check_circle_outline_rounded
                          : categoryIcon(lane),
                      color: color,
                      size: 19,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      context.l10n.categoryName(lane),
                      style: context.type.titleMedium?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (wide) ...[
                      const SizedBox(width: 9),
                      Text(
                        '${shelf.count(lane)}',
                        style: context.type.labelMedium?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BandHeading extends StatelessWidget {
  const _BandHeading(this.band);
  final ItemBand band;
  @override
  Widget build(BuildContext context) {
    final label = switch (band.special) {
      ItemKind.legendary => context.l10n.brawlLegendary,
      ItemKind.holiday => context.l10n.eventOnly,
      _ => context.l10n.specialGear,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(9, 13, 9, 5),
      child: Row(
        children: [
          if (band.cost case final cost?)
            SoulPrice(cost)
          else
            Text(
              band.tier == null || band.special == ItemKind.legendary
                  ? label
                  : '$label  ·  T${band.tier}',
              style: context.type.titleSmall,
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Divider(
              height: 1,
              color: context.luma.line.withValues(alpha: .65),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(
    this.item,
    this.size, {
    required this.onTap,
    required this.active,
  });
  final bool active;
  final ItemEntry item;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = itemTone(context, item.category);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: size >= 68 ? 4 : 2),
      child: Material(
        color: color.withValues(alpha: active ? .18 : .065),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: active ? BorderSide(color: color, width: 1.5) : BorderSide.none,
        ),
        child: InkWell(
          key: ValueKey('item-${item.id}'),
          borderRadius: BorderRadius.circular(14),
          hoverColor: color.withValues(alpha: .14),
          focusColor: color.withValues(alpha: .18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 5, 4, 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: size,
                  child: Center(
                    child: Stack(
                      children: [
                        AspectRatio(
                          aspectRatio: 1,
                          child: ItemIcon(
                            item,
                            size: size,
                            decodeSize: _maxIconSize,
                            radius: 11,
                          ),
                        ),
                        if (item.active)
                          Positioned(
                            right: 1,
                            bottom: 1,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Color(0xff152235),
                                shape: BoxShape.circle,
                              ),
                              child: Padding(
                                padding: EdgeInsets.all(2),
                                child: Icon(
                                  Icons.bolt_rounded,
                                  color: Color(0xffffda85),
                                  size: 13,
                                  semanticLabel: context.l10n.active,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                SizedBox(
                  height: MediaQuery.textScalerOf(context).scale(18),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      item.name,
                      maxLines: 1,
                      style: context.type.labelLarge?.copyWith(
                        fontSize: size >= 68 ? 15 : 14,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
