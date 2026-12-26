import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

typedef BattleSelection = ({int? hero, MatchKind? mode, Outcome? result});
const BattleSelection noFilters = (hero: null, mode: null, result: null);

class BattleFilters extends StatelessWidget {
  const BattleFilters({
    required this.history,
    required this.value,
    required this.onChanged,
    super.key,
  });
  final MatchHistory history;
  final BattleSelection value;
  final ValueChanged<BattleSelection> onChanged;

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final hero = value.hero;
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _Selector(
          id: 'hero',
          width: 150,
          selected: hero != null,
          text: hero == null ? '全部英雄' : desk.heroName(hero),
          menu: (controller) => [
            _HeroChoices(
              ids: history.allHeroes.map((entry) => entry.key).toList(),
              selected: hero,
              onSelect: (id) {
                controller.close();
                onChanged((hero: id, mode: value.mode, result: value.result));
              },
            ),
          ],
        ),
        _Selector(
          id: 'mode',
          width: 116,
          selected: value.mode != null,
          text: value.mode?.label ?? '全部模式',
          menu: (_) => [
            for (final kind in <MatchKind?>[
              null,
              MatchKind.ranked,
              MatchKind.casual,
              MatchKind.brawl,
              for (final extra in [
                MatchKind.custom,
                MatchKind.bots,
                MatchKind.other,
              ])
                if (history.games.any((g) => g.kind == extra)) extra,
            ])
              _Option(
                label: kind?.label ?? '全部模式',
                checked: value.mode == kind,
                onTap: () =>
                    onChanged((hero: hero, mode: kind, result: value.result)),
              ),
          ],
        ),
        _Selector(
          id: 'outcome',
          width: 116,
          selected: value.result != null,
          text: value.result?.label ?? '全部结果',
          menu: (_) => [
            for (final outcome in <Outcome?>[null, ...Outcome.values])
              _Option(
                label: outcome?.label ?? '全部结果',
                checked: value.result == outcome,
                onTap: () =>
                    onChanged((hero: hero, mode: value.mode, result: outcome)),
              ),
          ],
        ),
        if (value != noFilters)
          TextButton.icon(
            onPressed: () => onChanged(noFilters),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            icon: const Icon(Icons.restart_alt_rounded, size: 17),
            label: const Text('重置'),
          ),
      ],
    );
  }
}

class _Selector extends StatefulWidget {
  const _Selector({
    required this.id,
    required this.text,
    required this.width,
    required this.menu,
    this.selected = false,
  });
  final String id;
  final String text;
  final double width;
  final bool selected;
  final List<Widget> Function(MenuController) menu;

  @override
  State<_Selector> createState() => _SelectorState();
}

class _SelectorState extends State<_Selector> {
  final _controller = MenuController();

  @override
  Widget build(BuildContext context) {
    final tint = widget.selected
        ? context.colors.primary
        : context.colors.onSurface;
    return MenuAnchor(
      controller: _controller,
      alignmentOffset: const Offset(0, 5),
      menuChildren: widget.menu(_controller),
      builder: (_, controller, _) => SizedBox(
        width:
            widget.width *
            (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1, 1.5),
        child: OutlinedButton(
          key: Key('filter-${widget.id}'),
          onPressed: () =>
              controller.isOpen ? controller.close() : controller.open(),
          style: OutlinedButton.styleFrom(
            backgroundColor: widget.selected
                ? context.luma.selection
                : context.luma.panel,
            foregroundColor: tint,
            side: BorderSide(
              color: widget.selected
                  ? tint.withValues(alpha: .45)
                  : context.luma.line,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            minimumSize: const Size(0, 38),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: tint),
            ],
          ),
        ),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.label,
    required this.onTap,
    required this.checked,
  });
  final String label;
  final VoidCallback onTap;
  final bool checked;

  @override
  Widget build(BuildContext context) => MenuItemButton(
    onPressed: onTap,
    trailingIcon: checked
        ? Icon(Icons.check_rounded, size: 17, color: context.colors.primary)
        : null,
    child: Text(label),
  );
}

class _HeroChoices extends StatefulWidget {
  const _HeroChoices({
    required this.ids,
    required this.selected,
    required this.onSelect,
  });
  final List<int> ids;
  final int? selected;
  final ValueChanged<int?> onSelect;
  @override
  State<_HeroChoices> createState() => _HeroChoicesState();
}

class _HeroChoicesState extends State<_HeroChoices> {
  String _text = '';
  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final list = <int?>[
      if (_text.isEmpty) null,
      for (final id in widget.ids)
        if (desk.heroes[id]?.matches(_text) ??
            desk.heroName(id).contains(_text))
          id,
    ];
    return SizedBox(
      width: 245,
      height: (MediaQuery.sizeOf(context).height * .52).clamp(168, 360),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
            child: TextField(
              key: const Key('filter-hero-search'),
              autofocus: true,
              onChanged: (s) => setState(() => _text = s.trim()),
              onSubmitted: (_) {
                if (list.isNotEmpty) widget.onSelect(list.first);
              },
              decoration: const InputDecoration(
                isDense: true,
                hintText: '搜索英雄或拼音',
                prefixIcon: Icon(Icons.search_rounded, size: 19),
              ),
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? const Center(child: Text('没有用过该英雄'))
                : ListView.builder(
                    primary: false,
                    key: ValueKey(_text),
                    itemCount: list.length,
                    itemBuilder: (context, index) {
                      final id = list[index];
                      return InkWell(
                        key: Key('hero-option-$id'),
                        onTap: () => widget.onSelect(id),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              if (id == null)
                                const SizedBox.square(
                                  dimension: 28,
                                  child: Icon(Icons.groups_outlined),
                                )
                              else
                                HeroIcon(id, size: 28),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  id == null ? '全部英雄' : desk.heroName(id),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (widget.selected == id)
                                Icon(
                                  Icons.check_rounded,
                                  size: 17,
                                  color: context.colors.primary,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class BattlePager extends StatelessWidget {
  const BattlePager({
    required this.page,
    required this.onPage,
    required this.onSize,
    super.key,
  });
  final BattlePage page;
  final ValueChanged<int> onPage;
  final ValueChanged<int> onSize;

  @override
  Widget build(BuildContext context) => LumaResponsive(
    select: (width) =>
        (full: width >= 595, count: width >= 410, sizes: width >= 300),
    builder: (layout) {
      final current = page.number;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            if (layout.count) ...[
              Text('共 ${page.total} 场', style: context.type.bodySmall),
              const SizedBox(width: 14),
            ],
            if (layout.sizes)
              _Selector(
                id: 'size',
                text: '${page.size} 场 / 页',
                width: 124,
                menu: (_) => [
                  for (final size in [10, 20, 50])
                    _Option(
                      label: '$size 场 / 页',
                      checked: size == page.size,
                      onTap: () => onSize(size),
                    ),
                ],
              ),
            const Spacer(),
            IconButton(
              tooltip: '上一页',
              onPressed: current > 1 ? () => onPage(current - 1) : null,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            if (layout.full)
              for (final n in page.links)
                if (n == 0)
                  const SizedBox(width: 24, child: Center(child: Text('…')))
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Semantics(
                      selected: n == current,
                      label: '第 $n 页',
                      child: Material(
                        color: n == current
                            ? context.luma.selection
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                        child: InkWell(
                          key: Key('page-$n'),
                          onTap: () => onPage(n),
                          borderRadius: BorderRadius.circular(9),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: 34,
                              minHeight: 34,
                            ),
                            child: Center(
                              child: Text(
                                '$n',
                                style: context.type.labelLarge?.copyWith(
                                  color: n == current
                                      ? context.colors.primary
                                      : context.colors.onSurfaceVariant,
                                  fontWeight: n == current
                                      ? FontWeight.bold
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
            else
              Text('$current / ${page.count}', style: context.type.labelLarge),
            IconButton(
              tooltip: '下一页',
              onPressed: current < page.count
                  ? () => onPage(current + 1)
                  : null,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
      );
    },
  );
}
