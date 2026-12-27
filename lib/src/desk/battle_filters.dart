import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/desk/game_labels.dart';
import 'package:luma/src/desk/page_jump.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

typedef BattleSelection = ({int? hero, MatchKind? mode});
const BattleSelection noFilters = (hero: null, mode: null);

class BattleFilters extends StatelessWidget {
  const BattleFilters({
    required this.history,
    required this.value,
    required this.onChanged,
    this.showReset = true,
    super.key,
  });
  final MatchHistory history;
  final bool showReset;
  final BattleSelection value;
  final ValueChanged<BattleSelection> onChanged;

  @override
  Widget build(BuildContext context) {
    final hero = value.hero;
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        HeroChoice(
          key: const Key('filter-hero'),
          value: hero,
          ids: history.allHeroes.map((entry) => entry.key).toList(),
          includeAll: true,
          onChanged: (id) => onChanged((hero: id, mode: value.mode)),
        ),
        LumaSelect<MatchKind?>(
          key: const Key('filter-mode'),
          value: value.mode,
          options: const [
            null,
            MatchKind.ranked,
            MatchKind.casual,
            MatchKind.brawl,
          ],
          label: (kind) => kind == null
              ? context.l10n.allModes
              : context.l10n.matchMode(kind),
          onChanged: (kind) => onChanged((hero: hero, mode: kind)),
          accent: value.mode != null,
        ),
        if (showReset && value != noFilters)
          TextButton.icon(
            onPressed: () => onChanged(noFilters),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            icon: const Icon(Icons.restart_alt_rounded, size: 17),
            label: Text(context.l10n.reset),
          ),
      ],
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
    select: (width) {
      // 按总页数预留数字空间，翻到长页码时不切换布局。
      final extraDigits = (page.count.toString().length - 2).clamp(0, 5);
      return (
        full: width >= 770 + extraDigits * 88,
        count: width >= 500 + extraDigits * 38,
        sizes: width >= 380 + extraDigits * 24,
      );
    },
    builder: (layout) {
      final current = page.number;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (layout.count) ...[
            const SizedBox(width: 9),
            Text(
              context.l10n.gameCount(page.total),
              style: context.type.bodySmall,
            ),
            const SizedBox(width: 14),
          ],
          if (layout.sizes)
            LumaSelect<int>(
              key: const Key('filter-size'),
              value: page.size,
              options: const [10, 20, 50],
              width: 126,
              label: (size) => context.l10n.pageSize(size),
              onChanged: onSize,
            ),
          if (layout.sizes) const SizedBox(width: 10),
          PageButton(
            tooltip: context.l10n.previousPage,
            onPressed: current > 1 ? () => onPage(current - 1) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          if (!layout.full)
            PageJump(number: current, count: page.count, onPage: onPage),
          if (layout.full)
            for (final n in page.links)
              if (n == 0)
                const SizedBox(width: 24, child: Center(child: Text('…')))
              else
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 6,
                  ),
                  child: Semantics(
                    selected: n == current,
                    label: context.l10n.pageLabel(n),
                    child: Material(
                      color: n == current
                          ? context.luma.selection
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        key: Key('page-$n'),
                        onTap: () => onPage(n),
                        borderRadius: BorderRadius.circular(12),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: 34,
                            minHeight: 34,
                          ),
                          child: Center(
                            heightFactor: 1,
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
                ),
          PageButton(
            tooltip: context.l10n.nextPage,
            onPressed: current < page.count ? () => onPage(current + 1) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
          if (layout.full) ...[
            const SizedBox(width: 6),
            PageJump(number: current, count: page.count, onPage: onPage),
          ],
        ],
      );
    },
  );
}
