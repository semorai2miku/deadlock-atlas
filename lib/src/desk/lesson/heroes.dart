import 'dart:math';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/wiki_examples.dart';
import 'package:luma/src/desk/lesson/elements.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class HeroComparison extends StatefulWidget {
  const HeroComparison(this.catalog, {required this.growth, super.key});
  final ItemCatalog catalog;
  final bool growth;
  @override
  State<HeroComparison> createState() => _HeroComparisonState();
}

class _HeroComparisonState extends State<HeroComparison> {
  int? _left;
  int? _right;
  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final available = desk.heroes.values
        .where(
          (h) => widget.growth
              ? h.growth.isNotEmpty
              : widget.catalog.weapons.containsKey(h.weapon),
        )
        .toList();
    if (available.length < 2) return const SizedBox.shrink();
    final a =
        available.where((h) => h.id == _left).firstOrNull ?? available.first;
    final b =
        available.where((h) => h.id == _right && h.id != a.id).firstOrNull ??
        available.where((h) => h.id == 72 && h.id != a.id).firstOrNull ??
        available.firstWhere((h) => h.id != a.id);
    final t = context.l10n;
    final c = context.colors;
    Widget choice(bool left) => HeroChoice(
      key: ValueKey(left ? 'hero-a' : 'hero-b'),
      value: left ? a.id : b.id,
      ids: [
        for (final h in available)
          if (h.id != (left ? b.id : a.id)) h.id,
      ],
      onChanged: (id) => setState(() {
        if (left) {
          _left = id;
        } else {
          _right = id;
        }
      }),
    );

    final rows = <Widget>[];
    void compare(
      String name,
      String left,
      String right, {
      double? first,
      double? second,
    }) {
      rows.add(
        Padding(
          padding: const EdgeInsets.only(top: 15),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  left,
                  style: context.type.titleSmall?.copyWith(
                    color: c.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  name,
                  style: context.type.bodySmall?.copyWith(
                    color: c.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              Expanded(
                child: Text(
                  right,
                  textAlign: TextAlign.end,
                  style: context.type.titleSmall?.copyWith(
                    color: c.tertiary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      if (first != null &&
          second != null &&
          first.isFinite &&
          second.isFinite &&
          max(first, second) > 0) {
        final peak = max(first, second);
        Widget bar(Color color, double x, Alignment direction) => Expanded(
          child: Align(
            alignment: direction,
            child: FractionallySizedBox(
              widthFactor: (x / peak).clamp(0, 1),
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
        );
        rows.add(
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                bar(c.primary, first, Alignment.centerRight),
                const SizedBox(width: 8),
                bar(c.tertiary, second, Alignment.centerLeft),
              ],
            ),
          ),
        );
      }
    }

    if (widget.growth) {
      final x = {for (final e in a.growth) e.label: e.value};
      final y = {for (final e in b.growth) e.label: e.value};
      for (final key in {...x.keys, ...y.keys}) {
        compare(key, x[key] ?? '—', y[key] ?? '—');
      }
    } else {
      final x = widget.catalog.weapons[a.weapon]!;
      final y = widget.catalog.weapons[b.weapon]!;
      void stat(String name, double? left, double? right) {
        String format(double? n) =>
            n != null && n.isFinite ? shortNumber(n) : '—';
        compare(name, format(left), format(right), first: left, second: right);
      }

      double peak(HeroEntry h, WeaponStats stats) {
        final article = desk.api.wiki?.page('hero/${h.id}');
        return stats.peakDps(singleHit: article?.weapon?.singleHit == true);
      }

      final sustainedA = desk.api.wiki
          ?.page('hero/${a.id}')
          ?.values
          .where((m) => m.key == 'reloadDps')
          .firstOrNull;
      final sustainedB = desk.api.wiki
          ?.page('hero/${b.id}')
          ?.values
          .where((m) => m.key == 'reloadDps')
          .firstOrNull;
      stat(t.theoryDps, peak(a, x), peak(b, y));
      if (sustainedA != null && sustainedB != null) {
        stat(
          sustainedA.label,
          double.tryParse(sustainedA.value),
          double.tryParse(sustainedB.value),
        );
      }
      if (x.reload != null || y.reload != null) {
        compare(
          t.reload,
          x.reload == null ? '—' : t.timeSeconds(shortNumber(x.reload!)),
          y.reload == null ? '—' : t.timeSeconds(shortNumber(y.reload!)),
        );
      }
      stat(t.bulletDamage, x.damage, y.damage);
      stat(t.shotsPerSecond, x.shotsPerSecond, y.shotsPerSecond);
      stat(t.pelletCount, x.pellets.toDouble(), y.pellets.toDouble());
      stat(t.magazine, x.ammo?.toDouble(), y.ammo?.toDouble());
      if (x.speed != null || y.speed != null) {
        compare(
          t.bulletSpeed,
          x.speed == null ? '—' : t.speedMps(shortNumber(x.speed!)),
          y.speed == null ? '—' : t.speedMps(shortNumber(y.speed!)),
          first: x.speed,
          second: y.speed,
        );
      }
    }
    return ExamplePanel(
      title: widget.growth ? t.wikiGrowthComparison : t.wikiWeaponComparison,
      children: [
        LayoutBuilder(
          builder: (context, b) {
            if (b.maxWidth < 310 ||
                MediaQuery.textScalerOf(context).scale(14) > 18) {
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [choice(true), choice(false)],
              );
            }
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(child: choice(true)),
                const SizedBox(width: 8),
                Flexible(child: choice(false)),
              ],
            );
          },
        ),
        ...rows,
      ],
    );
  }
}

class UpgradeTrial extends StatefulWidget {
  const UpgradeTrial(this.catalog, {super.key});
  final ItemCatalog catalog;
  @override
  State<UpgradeTrial> createState() => _UpgradeTrialState();
}

class _UpgradeTrialState extends State<UpgradeTrial> {
  int? _hero;
  int _slot = 0;
  final _levels = [0, 0, 0, 0];

  void _reset() {
    _slot = 0;
    _levels.fillRange(0, 4, 0);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final desk = AtlasScope.of(context);
    final heroes = desk.heroes.values
        .where((h) => h.skills.length == 4)
        .toList();
    if (heroes.isEmpty) return const SizedBox.shrink();
    final hero = heroes.where((h) => h.id == _hero).firstOrNull ?? heroes.first;
    final abilities = [
      for (final key in hero.skills) widget.catalog.byName[key],
    ];
    final ability = abilities[_slot];
    final spent = _levels.map(WikiExamples.cost).reduce((a, b) => a + b);
    final level = _levels[_slot];
    final bonuses = level == 0
        ? null
        : ability?.skillLevels.elementAtOrNull(level - 1);
    return ExamplePanel(
      title: t.abilityOrder,
      trailing: IconButton(
        key: const Key('skill-demo-reset'),
        onPressed: () => setState(_reset),
        icon: const Icon(Icons.restart_alt_rounded, size: 18),
        tooltip: t.resetOrder,
      ),
      children: [
        HeroChoice(
          value: hero.id,
          ids: heroes.map((h) => h.id).toList(),
          onChanged: (id) => setState(() {
            _hero = id;
            _reset();
          }),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 8,
          children: [
            for (final (slot, item) in abilities.indexed)
              Semantics(
                button: true,
                selected: slot == _slot,
                label: item?.name,
                child: InkWell(
                  key: ValueKey('skill-demo-$slot'),
                  onTap: () => setState(() => _slot = slot),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: slot == _slot
                          ? context.colors.secondaryContainer
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ItemIcon(item, size: 41),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 1; i <= 3; i++)
                              Container(
                                width: 10,
                                height: 4,
                                margin: const EdgeInsets.all(1.5),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(2),
                                  color: i <= _levels[slot]
                                      ? context.colors.primary
                                      : context.colors.outlineVariant,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          ability?.name ?? t.skillName(_slot + 1),
          style: context.type.titleMedium,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 5,
          runSpacing: 6,
          children: [
            for (final (i, cost) in WikiExamples.pointCosts.indexed)
              FilterChip(
                key: ValueKey('ap-tier-$i'),
                label: Text(t.apUpgrade(cost)),
                selected: i < level,
                onSelected: (_) =>
                    setState(() => _levels[_slot] = level == i + 1 ? i : i + 1),
              ),
          ],
        ),
        if (bonuses != null && bonuses.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              bonuses.map((e) => '${e.label} ${e.value}'.trim()).join('\n'),
              style: context.type.bodyMedium?.copyWith(
                color: context.colors.primary,
                height: 1.5,
              ),
            ),
          ),
        const Divider(height: 22),
        ExampleResult(t.wikiApSpent, '$spent / 32', featured: true),
      ],
    );
  }
}
