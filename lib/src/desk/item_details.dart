import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/atlas/wiki_stats.dart';
import 'package:luma/src/desk/item_metrics.dart';
import 'package:luma/src/desk/item_visuals.dart';
import 'package:luma/src/desk/skill_card.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/desk/wiki_content.dart';
import 'package:luma/src/desk/wiki_metrics.dart';
import 'package:luma/src/desk/wiki_reference.dart';
import 'package:material_ui/material_ui.dart';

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

typedef _Selection = ({ItemEntry item, ItemKind? mode});

class _ItemDetailsState extends State<_ItemDetails> {
  late _Selection _current = (
    item: widget.item,
    mode: widget.kind ?? widget.item.kind,
  );
  final _back = <_Selection>[];

  // 合成关系在同一张卡片内跳转。回到已浏览的物品时恢复其比较选项。
  void _visit(ItemEntry item) => setState(() {
    final previous = _back.indexWhere((e) => e.item.id == item.id);
    if (previous >= 0) {
      _current = _back[previous];
      _back.removeRange(previous, _back.length);
    } else if (item.id != _current.item.id) {
      _back.add(_current);
      _current = (item: item, mode: item.kind);
    }
  });

  @override
  Widget build(BuildContext context) {
    final (:item, :mode) = _current;
    final article = AtlasScope.read(context).api.wiki?.page(item.key);
    final hasDetails =
        article != null &&
        (article.notes.isNotEmpty || article.tags.isNotEmpty);
    // 一条短注释或一组适用对象放在效果下方，避免为一个标签单独开栏。
    final wide =
        hasDetails &&
        (item.isAbility ||
            article.notes.length > 1 ||
            (article.notes.isNotEmpty && article.tags.isNotEmpty));
    final small = MediaQuery.sizeOf(context).width < 530;
    final gap = small ? 15.0 : 22.0;
    final accent = itemTone(context, item.category);
    final changes = switch (mode) {
      ItemKind.enhanced => item.enhanced,
      ItemKind.corrupted => item.corrupted,
      _ => const <PropertyLine>[],
    };
    final modes = [
      ?item.kind,
      if (item.enhanced.isNotEmpty) ItemKind.enhanced,
      if (item.corrupted.isNotEmpty) ItemKind.corrupted,
    ];
    return Dialog(
      key: const Key('item-detail'),
      clipBehavior: Clip.antiAlias,
      insetPadding: EdgeInsets.all(small ? 10 : 24),
      backgroundColor: context.luma.panel,
      constraints: BoxConstraints(maxWidth: wide ? 862 : 524),
      child: SelectionArea(
        key: ValueKey(item.id),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(gap, gap, 10, 0),
              child: _Header(
                item,
                article: article,
                small: small,
                back: _back.isEmpty ? null : () => _visit(_back.last.item),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                key: ValueKey(item.id),
                padding: EdgeInsets.fromLTRB(gap, 0, gap, gap),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (modes.length > 1)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Wrap(
                          spacing: 7,
                          runSpacing: 5,
                          children: [
                            for (final value in modes)
                              ChoiceChip(
                                label: Text(
                                  value == item.kind ? '基础' : value.title,
                                ),
                                selected: mode == value,
                                showCheckmark: false,
                                onSelected: (_) => setState(
                                  () => _current = (item: item, mode: value),
                                ),
                              ),
                          ],
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: item.isAbility
                          ? SkillCard(item, null, article)
                          : WikiColumns(
                              main: _ItemBody(
                                item: item,
                                article: article,
                                changes: changes,
                                mode: mode,
                                accent: accent,
                              ),
                              aside: hasDetails
                                  ? WikiNotes(
                                      notes: article.notes,
                                      tags: article.tags,
                                    )
                                  : null,
                            ),
                    ),
                    if (widget.catalog case final catalog?)
                      _Relations(item, catalog, _visit),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ItemBody extends StatelessWidget {
  const _ItemBody({
    required this.item,
    required this.article,
    required this.changes,
    required this.mode,
    required this.accent,
  });
  final ItemEntry item;
  final WikiPage? article;
  final List<PropertyLine> changes;
  final ItemKind? mode;
  final Color accent;
  @override
  Widget build(BuildContext context) {
    final article = this.article;
    final intro =
        article != null && article.summary.isNotEmpty && item.effects.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (intro) WikiEffectText(article.summary),
        if (changes.isNotEmpty) ...[
          _GroupTitle(
            mode == ItemKind.enhanced ? '增强变化' : '异化变化',
            Icons.compare_arrows_rounded,
            accent,
            first: !intro,
          ),
          ItemMetrics(changes, accent),
          if (mode == ItemKind.corrupted) const _Note('随机负面效果随抽取结果变化。'),
        ],
        for (final (i, group) in item.sections.indexed)
          _Effect(
            group,
            accent,
            changes.isEmpty ? itemReadings(item, group, article) : const [],
            first: i == 0 && !intro && changes.isEmpty,
          ),
        if (item.sections.isEmpty && changes.isEmpty && article == null)
          const _Note('暂无属性说明'),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.item, {required this.small, this.back, this.article});
  final ItemEntry item;
  final WikiPage? article;
  final bool small;
  final VoidCallback? back;

  @override
  Widget build(BuildContext context) {
    final color = itemTone(context, item.category);
    final subtitle = switch (item.kind) {
      ItemKind.holiday => '节日限定',
      ItemKind.legendary => '乱斗传说',
      _ when item.variantOf != null => '临时状态',
      _ when item.kind == null && !item.isAbility => '历史物品',
      _ => '',
    };
    final meta = Wrap(
      spacing: 12,
      runSpacing: 3,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          item.category,
          style: context.type.labelLarge?.copyWith(color: color),
        ),
        if (item.cost case final cost?) SoulPrice(cost),
        if (subtitle.isNotEmpty)
          Text(subtitle, style: context.type.labelMedium),
        if (article != null)
          for (final tag in article!.traits)
            if (tag != '街头乱斗' || item.kind != ItemKind.legendary)
              Text(tag, style: context.type.labelMedium),
        if (item.translated) Text('中文暂译', style: context.type.labelMedium),
      ],
    );
    final top = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (back != null)
          IconButton(
            tooltip: '上一件物品',
            onPressed: back,
            icon: const Icon(Icons.arrow_back_rounded, size: 19),
            constraints: const BoxConstraints.tightFor(width: 30, height: 38),
            padding: EdgeInsets.zero,
            alignment: Alignment.centerLeft,
          ),
        ItemIcon(item, size: small ? 50 : 66, radius: small ? 11 : 15),
        SizedBox(width: small ? 10 : 15),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.name,
                maxLines: small ? 3 : 2,
                overflow: TextOverflow.ellipsis,
                style:
                    (small ? context.type.titleMedium : context.type.titleLarge)
                        ?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (!small) ...[const SizedBox(height: 7), meta],
            ],
          ),
        ),
        if (!small && article != null) WikiSourceButton(article!),
        IconButton(
          key: const Key('close-item'),
          tooltip: '关闭',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close_rounded, size: 21),
        ),
      ],
    );
    if (!small) return top;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        top,
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(child: meta),
            if (article case final source?) WikiSourceButton(source),
          ],
        ),
      ],
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.title, this.icon, this.color, {this.first = false});
  final bool first;
  final String title;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: first ? 0 : 20, bottom: 10),
    child: Row(
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: 7),
        Text(
          title,
          style: context.type.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Divider(
            height: 1,
            color: context.luma.line.withValues(alpha: .62),
          ),
        ),
      ],
    ),
  );
}

class _Effect extends StatelessWidget {
  const _Effect(this.section, this.accent, this.stats, {required this.first});
  final bool first;
  final ItemSection section;
  final Color accent;
  final List<WikiMetric> stats;

  @override
  Widget build(BuildContext context) {
    // 变体页只展示本次变化的数值，避免把基础数值误读为变化后的结果。
    if (section.effects.isEmpty && stats.isEmpty) {
      return const SizedBox.shrink();
    }
    final (label, icon) = switch (section.type) {
      ItemSectionType.innate => ('基础属性', Icons.tune_rounded),
      ItemSectionType.active => ('主动效果', Icons.bolt_rounded),
      ItemSectionType.passive => ('被动效果', Icons.autorenew_rounded),
      ItemSectionType.legacy => ('属性与效果', Icons.info_outline_rounded),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _GroupTitle(label, icon, accent, first: first),
        for (final (i, text) in section.effects.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 7),
            child: WikiEffectText(text),
          ),
        if (stats.isNotEmpty) ...[
          if (section.effects.isNotEmpty) const SizedBox(height: 12),
          WikiValues(stats, accent: accent),
        ],
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Text(text, style: context.type.bodySmall),
  );
}

class _Relations extends StatelessWidget {
  const _Relations(this.item, this.catalog, this.visit);
  final ItemEntry item;
  final ItemCatalog catalog;
  final ValueChanged<ItemEntry> visit;

  @override
  Widget build(BuildContext context) {
    final groups = [
      (
        '合成材料',
        Icons.call_merge_rounded,
        [for (final name in item.components) ?catalog.byName[name]],
      ),
      ('可升级为', Icons.upgrade_rounded, catalog.upgradesTo(item.key).toList()),
      ('相关状态', Icons.swap_horiz_rounded, catalog.variantsOf(item.key).toList()),
      ('原始物品', Icons.undo_rounded, [?catalog.byName[item.variantOf]]),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (title, icon, entries) in groups)
          if (entries.isNotEmpty) ...[
            _GroupTitle(title, icon, context.colors.primary),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final entry in entries)
                  ActionChip(
                    key: ValueKey('related-${entry.id}'),
                    avatar: ItemIcon(entry, size: 24, radius: 6),
                    label: Text(entry.name, overflow: TextOverflow.ellipsis),
                    onPressed: () => visit(entry),
                  ),
              ],
            ),
          ],
      ],
    );
  }
}
