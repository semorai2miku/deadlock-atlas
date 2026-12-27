import 'dart:async';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/desk/hero_details.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class HeroBrowser extends StatefulWidget {
  const HeroBrowser({super.key});
  @override
  State<HeroBrowser> createState() => _HeroBrowserState();
}

class _HeroBrowserState extends State<HeroBrowser> {
  final _search = TextEditingController();
  int? _selected;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    if (desk.heroes.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: desk.loadingHeroes
              ? const LumaStatus.loading()
              : LumaStatus.failure(
                  title: context.l10n.heroesUnavailable,
                  retry: () => unawaited(desk.loadHeroes()),
                ),
        ),
      );
    }
    final term = _search.text.trim();
    final matches = desk.api.wiki?.search(term) ?? const <String>{};
    final heroes = desk.heroes.values
        .where(
          (hero) =>
              desk.matchesHero(hero.id, term) ||
              matches.contains('hero/${hero.id}') ||
              hero.skills.any(matches.contains),
        )
        .toList();
    final hero = desk.heroes[_selected];
    final picker = Column(
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('wiki-hero-search'),
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: hero == null
                      ? context.l10n.heroSearchHint
                      : context.l10n.hero,
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: context.l10n.clearInput,
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => setState(_search.clear),
                        ),
                ),
              ),
            ),
            if (desk.heroError)
              IconButton(
                onPressed: desk.loadHeroes,
                tooltip: context.l10n.usingLocal,
                icon: const Icon(Icons.cloud_off_outlined, size: 19),
              ),
          ],
        ),
        SizedBox(height: context.luma.gap),
        Expanded(
          child: heroes.isEmpty
              ? Center(child: Text(context.l10n.noMatchingHeroes))
              : _HeroIndex(
                  heroes,
                  selected: hero?.id,
                  onTap: (id) {
                    FocusManager.instance.primaryFocus?.unfocus();
                    setState(() => _selected = id);
                  },
                ),
        ),
      ],
    );
    if (hero == null) return picker;
    final reader = HeroDetails(
      hero,
      key: ValueKey(hero.id),
      onClose: () => setState(() => _selected = null),
    );
    return LumaResponsive(
      select: (width) => width >= 780,
      builder: (split) => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (split) ...[
            SizedBox(
              width: MediaQuery.textScalerOf(context).scale(210),
              child: picker,
            ),
            SizedBox(width: context.luma.gap),
          ],
          Expanded(key: const Key('wiki-hero-reader'), child: reader),
        ],
      ),
    );
  }
}

class _HeroIndex extends StatefulWidget {
  const _HeroIndex(this.heroes, {required this.selected, required this.onTap});
  final List<HeroEntry> heroes;
  final int? selected;
  final ValueChanged<int> onTap;

  @override
  State<_HeroIndex> createState() => _HeroIndexState();
}

class _HeroIndexState extends State<_HeroIndex> {
  final _rail = ScrollController(keepScrollOffset: false);
  (int?, int, int, double)? _anchor;

  @override
  void dispose() {
    _rail.dispose();
    super.dispose();
  }

  void _reveal(double extent) {
    final id = widget.selected;
    if (id == null) return;
    final index = widget.heroes.indexWhere((hero) => hero.id == id);
    final next = (id, index, widget.heroes.length, extent);
    if (_anchor == next) return;
    _anchor = next;
    if (index < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _anchor != next || !_rail.hasClients) return;
      final position = _rail.position;
      final start = index * extent;
      final viewport = position.viewportDimension;
      if (start < position.pixels ||
          start + extent > position.pixels + viewport) {
        _rail.jumpTo(
          (start - (viewport - extent) / 2).clamp(
            0.0,
            position.maxScrollExtent,
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final heroes = widget.heroes;
    final selected = widget.selected;
    final rail = selected != null;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final height = (rail ? 54.0 : 80.0) * scale.clamp(1.0, 1.6);
    if (rail) _reveal(height + 5);
    return LumaResponsive(
      select: (width) => rail ? 1 : (width / 208).floor().clamp(1, 6),
      builder: (count) => GridView.builder(
        key: PageStorageKey(('hero-index', rail)),
        controller: rail ? _rail : null,
        primary: false,
        padding: EdgeInsets.only(
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
        ),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: count,
          mainAxisExtent: height,
          mainAxisSpacing: rail ? 5 : 12,
          crossAxisSpacing: 12,
        ),
        itemCount: heroes.length,
        itemBuilder: (context, i) {
          final hero = heroes[i];
          final active = selected == hero.id;
          final ink = active
              ? context.colors.onPrimaryContainer
              : context.colors.onSurface;
          return Semantics(
            selected: active,
            child: Material(
              color: active
                  ? context.colors.primaryContainer
                  : rail
                  ? Colors.transparent
                  : context.luma.panel,
              borderRadius: BorderRadius.circular(rail ? 13 : 18),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: ValueKey('wiki-hero-${hero.id}'),
                onTap: () => widget.onTap(hero.id),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: rail ? 10 : 12),
                  child: Row(
                    children: [
                      AtlasImage(
                        hero.icon,
                        size: rail ? 36 : 52,
                        label: hero.name,
                        radius: 12,
                      ),
                      SizedBox(width: rail ? 10 : 14),
                      Expanded(
                        child: Text(
                          hero.name,
                          style:
                              (rail
                                      ? context.type.labelLarge
                                      : context.type.titleMedium)
                                  ?.copyWith(color: ink),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
