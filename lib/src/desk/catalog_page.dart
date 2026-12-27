import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/desk/field/workspace.dart';
import 'package:luma/src/desk/hero_browser.dart';
import 'package:luma/src/desk/item_browser.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/desk/wiki_topics.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

enum _Shelf { items, heroes, combat, map, match }

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key});
  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: _Shelf.values.length, vsync: this)
    ..addListener(_select);
  final _opened = {_Shelf.items};
  var _current = _Shelf.items;

  void _select() {
    final target = _Shelf.values[_tabs.index];
    if (_current == target) return;
    FocusManager.instance.primaryFocus?.unfocus();
    Tooltip.dismissAllToolTips();
    setState(() {
      _opened.add(target);
      _current = target;
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _WikiHeader(_tabs),
        SizedBox(height: context.luma.gap),
        Expanded(
          child: IndexedStack(
            index: _current.index,
            sizing: StackFit.expand,
            children: [
              // IndexedStack wraps each slot. Keep the indices stable even when
              // someone visits the fourth tab before the second one.
              for (final shelf in _Shelf.values)
                if (!_opened.contains(shelf))
                  const SizedBox.shrink()
                else
                  LumaRetainedPage(
                    key: ValueKey(shelf),
                    active: shelf == _current,
                    child: switch (shelf) {
                      _Shelf.items => const ItemBrowser(),
                      _Shelf.heroes => const HeroBrowser(),
                      _Shelf.combat => const WikiTopics(WikiChapter.combat),
                      _Shelf.map => const FieldWorkspace(),
                      _Shelf.match => const WikiTopics(WikiChapter.match),
                    },
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

class _WikiHeader extends StatefulWidget {
  const _WikiHeader(this.tabs);
  final TabController tabs;

  @override
  State<_WikiHeader> createState() => _WikiHeaderState();
}

class _WikiHeaderState extends State<_WikiHeader> {
  bool _busy = false;

  Future<void> _refresh() async {
    final check = AtlasScope.read(context).checkWiki;
    if (_busy || check == null) return;
    setState(() => _busy = true);
    var result = WikiCheck.unavailable;
    try {
      result = await check();
    } on Exception {
      result = WikiCheck.unavailable;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted || AtlasScope.read(context).section != Section.catalog) return;
    notifyUser(context, switch (result) {
      WikiCheck.updated => context.l10n.wikiUpdated,
      WikiCheck.current => context.l10n.wikiCurrent,
      WikiCheck.unavailable => context.l10n.wikiFailed,
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final choices = [
      (l10n.items, Icons.inventory_2_outlined),
      (l10n.hero, Icons.people_alt_outlined),
      (l10n.wikiCombat, Icons.flash_on_outlined),
      (l10n.wikiMap, Icons.map_outlined),
      (l10n.wikiMatch, Icons.sports_esports_outlined),
    ];
    return LumaResponsive(
      select: (width) =>
          (heading: width >= 580, icons: width >= 780, compact: width < 450),
      builder: (layout) => Row(
        children: [
          if (layout.heading) ...[
            Text(l10n.wiki, style: context.type.headlineSmall),
            const SizedBox(width: 24),
          ],
          Expanded(
            child: TabBar(
              controller: widget.tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              dividerHeight: 0,
              labelStyle: context.type.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              unselectedLabelColor: context.colors.onSurfaceVariant,
              labelPadding: EdgeInsets.symmetric(
                horizontal: layout.compact ? 10 : 16,
              ),
              tabs: [
                for (final (i, pair) in choices.indexed)
                  Tab(
                    key: ValueKey('wiki-${_Shelf.values[i].name}'),
                    height: 40,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (layout.icons) ...[
                          Icon(pair.$2, size: 18),
                          const SizedBox(width: 7),
                        ],
                        Text(pair.$1),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (AtlasScope.read(context).checkWiki != null)
            IconButton(
              key: const Key('wiki-refresh'),
              tooltip: l10n.wikiRefresh,
              icon: _busy
                  ? const SizedBox.square(
                      dimension: 17,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_sync_outlined, size: 21),
              onPressed: _busy ? null : _refresh,
            ),
        ],
      ),
    );
  }
}
