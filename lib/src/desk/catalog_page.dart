import 'dart:async';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/desk/hero_details.dart';
import 'package:luma/src/desk/item_browser.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key});
  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  bool _items = true;
  String _filter = '';
  final _text = TextEditingController();
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final matches = desk.api.wiki?.search(_filter) ?? const <String>{};
    final heroes = _items
        ? const <HeroEntry>[]
        : desk.heroes.values
              .where(
                (e) =>
                    e.matches(_filter) ||
                    matches.contains('hero/${e.id}') ||
                    e.skills.any(matches.contains),
              )
              .toList();
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHead(
            _items ? context.l10n.itemIndex : context.l10n.heroIndex,
            trailing: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: true, label: Text(context.l10n.items)),
                ButtonSegment(value: false, label: Text(context.l10n.hero)),
              ],
              selected: {_items},
              onSelectionChanged: (selected) => setState(() {
                _items = selected.first;
                _filter = '';
                _text.clear();
              }),
            ),
          ),
          if (!_items) ...[
            TextField(
              controller: _text,
              onChanged: (value) => setState(() => _filter = value.trim()),
              decoration: InputDecoration(
                hintText: context.l10n.heroSearchHint,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _text.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: context.l10n.clearInput,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(() {
                          _text.clear();
                          _filter = '';
                        }),
                      ),
              ),
            ),
            SizedBox(height: context.luma.gap),
          ],
          if (_items)
            const Expanded(child: ItemBrowser())
          else if (desk.heroes.isEmpty)
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: desk.loadingHeroes
                      ? const LumaStatus.loading()
                      : LumaStatus.failure(
                          title: context.l10n.heroesUnavailable,
                          retry: () => unawaited(desk.loadHeroes()),
                        ),
                ),
              ),
            )
          else ...[
            if (desk.heroError)
              TextButton.icon(
                onPressed: desk.loadHeroes,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(context.l10n.usingLocal),
              ),
            Expanded(
              child: heroes.isEmpty
                  ? Center(child: Text(context.l10n.noMatchingHeroes))
                  : _CatalogGrid(
                      count: heroes.length,
                      buildTile: (context, index) {
                        final hero = heroes[index];
                        return _GridButton(
                          leading: AtlasImage(
                            hero.icon,
                            size: 52,
                            label: hero.name,
                            radius: 14,
                          ),
                          title: hero.name,
                          onTap: () => pushPage(context, HeroDetails(hero)),
                        );
                      },
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CatalogGrid extends StatelessWidget {
  const _CatalogGrid({required this.count, required this.buildTile});
  final int count;
  final IndexedWidgetBuilder buildTile;
  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LumaResponsive(
      select: (width) => (width / 212).floor().clamp(1, 6),
      builder: (columns) {
        return GridView.builder(
          padding: const EdgeInsets.only(bottom: 24),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisExtent: 80 * scale.clamp(1, 1.6),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: count,
          itemBuilder: buildTile,
        );
      },
    );
  }
}

class _GridButton extends StatelessWidget {
  const _GridButton({
    required this.leading,
    required this.title,
    required this.onTap,
  });
  final Widget leading;
  final String title;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: context.luma.panel,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: context.type.titleMedium,
                overflow: TextOverflow.ellipsis,
                maxLines: 2,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
