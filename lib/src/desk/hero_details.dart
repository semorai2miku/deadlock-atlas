import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/desk/attribute_grid.dart';
import 'package:luma/src/desk/item_visuals.dart';
import 'package:luma/src/desk/mouse_back.dart';
import 'package:luma/src/desk/skill_card.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/desk/wiki_content.dart';
import 'package:luma/src/desk/wiki_reference.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class HeroDetails extends StatelessWidget {
  const HeroDetails(this.hero, {this.onClose, super.key});
  final VoidCallback? onClose;
  final HeroEntry hero;

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final book = desk.api.wiki;
    final article = book?.page('hero/${hero.id}');
    final gap = SizedBox(height: context.luma.gap);
    void builds() {
      desk.showBuilds(hero.id);
      Navigator.of(context).popUntil((route) => route.isFirst);
    }

    final close = onClose;
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (article != null) ...[
          WikiSourceButton(article),
          const SizedBox(width: 6),
        ],
        if (MediaQuery.sizeOf(context).width < 480)
          IconButton.filled(
            tooltip: context.l10n.viewBuilds,
            icon: const Icon(Icons.layers_outlined),
            onPressed: builds,
          )
        else
          FilledButton.icon(
            icon: const Icon(Icons.layers_outlined),
            label: Text(context.l10n.viewBuilds),
            onPressed: builds,
          ),
      ],
    );
    final body = QueryView<ItemCatalog>(
      query: desk.api.items(),
      builder: (context, data, _) {
        final catalog = data.value;
        return ReadingPage(
          key: PageStorageKey(('wiki-hero', hero.id)),
          children: [
            if (data.failure != null) SyncLine(data),
            _Overview(hero, article, catalog.weapons[hero.weapon]),
            gap,
            Text(context.l10n.abilities, style: context.type.titleLarge),
            gap,
            if (hero.skills.isEmpty)
              LumaPanel(child: Text(context.l10n.noAbilities)),
            for (final (index, key) in hero.skills.indexed) ...[
              if (catalog.byName[key] case final skill?)
                SkillCard(skill, index + 1, book?.page(key), key: ValueKey(key))
              else
                LumaPanel(child: Text(context.l10n.missingAbility(index + 1))),
              gap,
            ],
          ],
        );
      },
    );
    return SelectionArea(
      child: close == null
          ? PageRouteFrame(title: hero.name, action: actions, body: body)
          : MouseBack(
              onBack: close,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton(
                        key: const Key('wiki-hero-close'),
                        tooltip: context.l10n.allHeroesLabel,
                        onPressed: close,
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          hero.name,
                          style: context.type.titleLarge,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      actions,
                    ],
                  ),
                  const SizedBox(height: 10),
                  Expanded(child: body),
                ],
              ),
            ),
    );
  }
}

enum _Section { initial, weapon, growth }

class _Overview extends StatefulWidget {
  const _Overview(this.hero, this.article, this.weapon);
  final HeroEntry hero;
  final WikiPage? article;
  final WeaponStats? weapon;
  @override
  State<_Overview> createState() => _OverviewState();
}

class _OverviewState extends State<_Overview> {
  _Section? expanded;

  @override
  Widget build(BuildContext context) => LumaResponsive(
    select: (width) => (narrow: width < 650, ample: width >= 1050),
    builder: (layout) => _overview(context, layout.narrow, layout.ample),
  );

  Widget _overview(BuildContext context, bool narrow, bool ample) {
    final hero = widget.hero;
    final article = widget.article;
    final tags = [
      ...?article?.tags,
      if (hero.complexity != null) context.l10n.complexity(hero.complexity!),
    ];
    final lines = switch (expanded) {
      _Section.initial => hero.stats,
      _Section.growth => hero.growth,
      _Section.weapon when widget.weapon != null => _weaponLines(
        context,
        widget.weapon!,
        article,
      ),
      _ => const <PropertyLine>[],
    };
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final showSummary =
        article != null && widget.weapon != null && ample && scale <= 1.15;
    Widget toggle(_Section id, String text, IconData icon) => FilterChip(
      selected: expanded == id,
      showCheckmark: false,
      avatar: Icon(icon, size: 17),
      label: Text(text),
      onSelected: (on) => setState(() => expanded = on ? id : null),
    );
    final actions = Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        if (hero.stats.isNotEmpty)
          toggle(
            _Section.initial,
            context.l10n.baseStats,
            Icons.shield_outlined,
          ),
        if (widget.weapon != null)
          toggle(
            _Section.weapon,
            context.l10n.primaryWeapon,
            Icons.gps_fixed_rounded,
          ),
        if (hero.growth.isNotEmpty)
          toggle(
            _Section.growth,
            context.l10n.statGrowth,
            Icons.trending_up_rounded,
          ),
      ],
    );
    return LumaPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AtlasImage(
                hero.card ?? hero.icon,
                size: narrow ? 66 : 96,
                fit: BoxFit.contain,
                radius: 16,
                label: hero.name,
              ),
              SizedBox(width: context.luma.gap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (tags.isNotEmpty) WikiTags(tags),
                    if (article != null) ...[
                      if (tags.isNotEmpty) const SizedBox(height: 8),
                      Text(
                        article.summary,
                        style: context.type.bodyLarge?.copyWith(height: 1.6),
                      ),
                    ],
                    if (!narrow) ...[const SizedBox(height: 8), actions],
                  ],
                ),
              ),
              if (showSummary) ...[
                const SizedBox(width: 20),
                _Highlights(hero, widget.weapon!, article),
              ],
            ],
          ),
          if (narrow) ...[const SizedBox(height: 12), actions],
          if (article != null && article.traits.isNotEmpty)
            _InnateTraits(article.traits),
          if (lines.isNotEmpty) ...[
            SizedBox(height: context.luma.gap),
            if (expanded == _Section.weapon && article?.weapon != null) ...[
              Text(
                article!.weapon!.name,
                style: context.type.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                article.weapon!.note,
                style: context.type.bodyLarge?.copyWith(height: 1.6),
              ),
              const SizedBox(height: 12),
            ],
            if (expanded == _Section.growth) ...[
              Text(context.l10n.perBoon, style: context.type.titleMedium),
              const SizedBox(height: 8),
            ],
            AttributeGrid(lines),
          ],
        ],
      ),
    );
  }
}

class _InnateTraits extends StatelessWidget {
  const _InnateTraits(this.traits);
  final List<String> traits;

  @override
  Widget build(BuildContext context) {
    final ink = context.colors.primary;
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.auto_awesome_rounded, size: 17, color: ink),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            context.l10n.innate,
            style: context.type.titleSmall?.copyWith(
              color: ink,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
    final body = Text(
      traits.join('\n'),
      style: context.type.bodyMedium?.copyWith(height: 1.65),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Divider(height: 28, color: context.luma.line),
        if (MediaQuery.sizeOf(context).width < 650) ...[
          label,
          const SizedBox(height: 6),
          body,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: label,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(flex: 7, child: body),
            ],
          ),
      ],
    );
  }
}

class _Highlights extends StatelessWidget {
  const _Highlights(this.hero, this.weapon, this.article);
  final HeroEntry hero;
  final WeaponStats weapon;
  final WikiPage article;

  @override
  Widget build(BuildContext context) {
    final stats = {for (final row in hero.stats) row.label: row.value};
    final damage = weapon.peakDps(singleHit: article.weapon?.singleHit == true);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (label, value, icon, color) in [
          (
            context.l10n.weaponDps,
            damage.toStringAsFixed(1),
            Icons.gps_fixed_rounded,
            itemTone(context, '武器'),
          ),
          if (stats[context.isEnglish ? 'Max health' : '最大生命']
              case final health?)
            (
              context.l10n.health,
              health,
              Icons.favorite_border_rounded,
              itemTone(context, '活力'),
            ),
          if (stats[context.isEnglish ? 'Move speed' : '移动速度']
              case final speed?)
            (
              context.l10n.movement,
              speed,
              Icons.directions_run_rounded,
              context.colors.primary,
            ),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, color: color, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: context.type.labelMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  value,
                  style: context.type.titleLarge?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

List<PropertyLine> _weaponLines(
  BuildContext context,
  WeaponStats stats,
  WikiPage? page,
) {
  String decimal(num number) =>
      number.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  PropertyLine property(String title, String value) =>
      (label: title, value: value, detail: '');
  return [
    property(
      stats.spinCycle == null ? context.l10n.theoryDps : context.l10n.maxDps,
      stats
          .peakDps(singleHit: page?.weapon?.singleHit == true)
          .toStringAsFixed(1),
    ),
    property(context.l10n.bulletDamage, decimal(stats.damage)),
    property(
      stats.spinCycle == null
          ? context.l10n.shotsPerSecond
          : context.l10n.startFireRate,
      decimal(stats.shotsPerSecond),
    ),
    if (stats.spinCycle case final peak?)
      property(context.l10n.maxFireRate, decimal(1 / peak)),
    if (stats.ammo != null) property(context.l10n.magazine, '${stats.ammo}'),
    if (stats.reload != null)
      property(
        context.l10n.reload,
        context.l10n.timeSeconds(decimal(stats.reload!)),
      ),
    if (stats.burst > 1)
      property(context.l10n.burst, context.l10n.shots(stats.burst)),
    if (stats.pellets > 1)
      property(context.l10n.pelletCount, context.l10n.pellets(stats.pellets)),
    if (stats.speed != null)
      property(
        context.l10n.bulletSpeed,
        context.l10n.speedMps(decimal(stats.speed!)),
      ),
    if (page?.weapon?.canCrit == false)
      property(context.l10n.crits, context.l10n.none)
    else if (stats.critical != null)
      property(context.l10n.criticalDamage, '${decimal(stats.critical!)}×'),
    if (stats.falloffStart != null && stats.falloffEnd != null)
      property(
        context.l10n.damageFalloff,
        context.l10n.rangeMetres(
          decimal(stats.falloffStart!),
          decimal(stats.falloffEnd!),
        ),
      ),
    for (final line in page?.values ?? const <WikiMetric>[])
      property(line.label, line.value),
  ];
}
