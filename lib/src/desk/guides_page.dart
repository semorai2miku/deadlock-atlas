import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/desk/community_guides.dart';
import 'package:luma/src/desk/guide_details.dart';
import 'package:luma/src/desk/guide_editor.dart';
import 'package:luma/src/desk/guide_marks.dart';
import 'package:luma/src/desk/mouse_back.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class GuidesPage extends StatelessWidget {
  const GuidesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final saved = desk.personalGuides;
    return LumaPageStack(
      index: saved ? 1 : 0,
      builders: [
        (_) => LumaRetainedPage(
          active: !saved,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LumaResponsive(
                select: (width) => (
                  shortTitle: width < (context.isEnglish ? 395 : 280),
                  iconOnly: width < (context.isEnglish ? 296 : 278),
                ),
                builder: (layout) => PageHead(
                  layout.shortTitle
                      ? context.l10n.builds
                      : context.l10n.communityBuilds,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const _CreateButton(),
                      const SizedBox(width: 8),
                      _CollectionButton(iconOnly: layout.iconOnly),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: CommunityGuides(
                  hero: desk.selectedHero,
                  onSelect: (guide, credit) => pushPage(
                    context,
                    GuideDetails(
                      SavedGuide.copy(guide),
                      personal: false,
                      credit: credit,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        (_) => LumaRetainedPage(
          active: saved,
          child: MouseBack(
            onBack: () => desk.showBuilds(desk.selectedHero),
            child: const _SavedGuides(),
          ),
        ),
      ],
    );
  }
}

class _CollectionButton extends StatelessWidget {
  const _CollectionButton({required this.iconOnly});
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    void open() {
      FocusManager.instance.primaryFocus?.unfocus();
      Tooltip.dismissAllToolTips();
      AtlasScope.read(context).showSavedGuides();
    }

    const key = Key('saved-guides');
    const star = Icon(Icons.star_outline_rounded, size: 19);
    final title = context.l10n.favorites;
    return iconOnly
        ? IconButton.outlined(
            key: key,
            tooltip: title,
            onPressed: open,
            icon: star,
          )
        : OutlinedButton.icon(
            key: key,
            icon: star,
            label: Text(title),
            onPressed: open,
          );
  }
}

class _CreateButton extends StatelessWidget {
  const _CreateButton();

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
    key: const Key('new-guide'),
    tooltip: context.l10n.newBuild,
    onPressed: AtlasScope.of(context).heroes.isEmpty
        ? null
        : () async {
            final entry = await createGuide(context);
            if (entry == null || !context.mounted) return;
            pushPage(
              context,
              GuideDetails(entry, personal: true, newDraft: true),
            );
          },
    icon: const Icon(Icons.add_rounded),
  );
}

class _SavedGuides extends StatefulWidget {
  const _SavedGuides();
  @override
  State<_SavedGuides> createState() => _SavedGuidesState();
}

class _SavedGuidesState extends State<_SavedGuides> {
  bool? _showSaved;
  int? _hero;

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final library = desk.library;
    final personal =
        _showSaved ?? (library.bookmarks.isEmpty && library.guides.isNotEmpty);
    final ids = {
      for (final guide in library.bookmarks) guide.hero,
      for (final guide in library.guides) guide.hero,
    }.toList()..sort((a, b) => desk.heroName(a).compareTo(desk.heroName(b)));
    final selected = ids.contains(_hero) ? _hero : null;
    bool matches(SavedGuide g) => selected == null || g.hero == selected;
    final originals = library.bookmarks.where(matches).toList();
    final copies = library.guides.where(matches).toList();
    final entries = personal ? copies : originals;
    void back() => desk.showBuilds(desk.selectedHero);
    final t = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final wide =
                box.maxWidth >= MediaQuery.textScalerOf(context).scale(460);
            return PageHead(
              t.favorites,
              back: wide ? null : back,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (wide) ...[
                    TextButton.icon(
                      key: const Key('back-to-community'),
                      onPressed: back,
                      label: Text(t.backToCommunity),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const SizedBox(width: 12),
                  ],
                  const _CreateButton(),
                ],
              ),
            );
          },
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (ids.isNotEmpty)
              HeroChoice(
                key: const Key('saved-hero'),
                value: selected,
                ids: ids,
                includeAll: true,
                onChanged: (hero) => setState(() => _hero = hero),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final (isCopy, label, count, icon) in [
                  (false, t.bookmarks, originals.length, Icons.star_rounded),
                  (
                    true,
                    t.localCopies,
                    copies.length,
                    Icons.file_copy_outlined,
                  ),
                ])
                  ChoiceChip(
                    key: ValueKey(isCopy ? 'saved-copies' : 'saved-originals'),
                    avatar: Icon(icon, size: 17),
                    showCheckmark: false,
                    label: Text('$label  $count'),
                    selected: personal == isCopy,
                    onSelected: (_) => setState(() => _showSaved = isCopy),
                  ),
              ],
            ),
          ],
        ),
        SizedBox(height: context.luma.gap),
        Expanded(
          child: entries.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        LumaStatus.empty(
                          title: personal ? t.noSavedGuides : t.noBookmarks,
                        ),
                        FilledButton.tonalIcon(
                          onPressed: back,
                          icon: const Icon(Icons.layers_outlined, size: 18),
                          label: Text(t.browseCommunity),
                        ),
                      ],
                    ),
                  ),
                )
              : QueryView<ItemCatalog>(
                  query: desk.api.items(),
                  builder: (_, data, _) =>
                      _list(desk, entries, data.value, personal, selected),
                  fallback: (_, _, _) =>
                      _list(desk, entries, null, personal, selected),
                ),
        ),
      ],
    );
  }

  Widget _list(
    AtlasState desk,
    List<SavedGuide> guides,
    ItemCatalog? catalog,
    bool personal,
    int? selected,
  ) {
    final groups = <int, List<SavedGuide>>{};
    for (final guide in guides) {
      (groups[guide.hero] ??= []).add(guide);
    }
    // 分类按最近收藏或修改排序，组内保留用户原有顺序。
    final rows = [
      for (final group in groups.values)
        for (final (i, guide) in group.indexed)
          (guide: guide, count: i == 0 ? group.length : null),
    ];
    return ListView.separated(
      key: PageStorageKey((personal, selected)),
      itemCount: rows.length,
      padding: EdgeInsets.only(
        bottom: 18 + MediaQuery.paddingOf(context).bottom,
      ),
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final row = rows[i];
        final guide = row.guide;
        final card = _guideCard(context, guide, personal, catalog);
        final count = row.count;
        if (count == null || selected != null) return card;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              key: ValueKey('saved-heading-${guide.hero}'),
              padding: EdgeInsets.only(top: i == 0 ? 0 : 10, bottom: 10),
              child: Row(
                children: [
                  HeroIcon(guide.hero, size: 32),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      desk.heroName(guide.hero),
                      style: context.type.titleMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$count',
                    style: context.type.labelLarge?.copyWith(
                      color: context.colors.primary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(child: Divider()),
                ],
              ),
            ),
            card,
          ],
        );
      },
    );
  }

  Widget _guideCard(
    BuildContext context,
    SavedGuide guide,
    bool personal,
    ItemCatalog? catalog,
  ) {
    final gear = {
      for (final optional in [false, true])
        optional: guide.sections
            .where((s) => s.optional == optional)
            .expand((s) => s.items)
            .toSet()
            .take(8),
    };
    return LumaPanel(
      padding: EdgeInsets.zero,
      child: InkWell(
        key: ValueKey('stored-$personal-${guide.hero}-${guide.id}'),
        onTap: () => pushPage(
          context,
          personal
              ? GuideDetails(guide, personal: true, catalog: catalog)
              : OriginalGuide(guide),
        ),
        child: Padding(
          padding: EdgeInsets.all(context.luma.padding),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      guide.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.type.titleMedium,
                    ),
                    if (catalog != null)
                      for (final MapEntry(key: optional, value: ids)
                          in gear.entries)
                        if (ids.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 5,
                            runSpacing: 5,
                            children: [
                              EquipmentKindBadge(optional, small: true),
                              for (final id in ids)
                                Tooltip(
                                  message: catalog.byId[id]?.name ?? '#$id',
                                  child: ItemIcon(
                                    catalog.byId[id],
                                    size: 32,
                                    radius: 8,
                                  ),
                                ),
                            ],
                          ),
                        ],
                  ],
                ),
              ),
              if (!personal) BookmarkBuild(guide),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
