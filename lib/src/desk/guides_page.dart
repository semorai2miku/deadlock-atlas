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
              PageHead(
                context.l10n.communityBuilds,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _CreateButton(),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      key: const Key('saved-guides'),
                      icon: const Icon(Icons.star_outline_rounded, size: 19),
                      label: Text(context.l10n.favorites),
                      onPressed: () {
                        FocusManager.instance.primaryFocus?.unfocus();
                        Tooltip.dismissAllToolTips();
                        desk.showSavedGuides();
                      },
                    ),
                  ],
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

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final library = desk.library;
    final personal =
        _showSaved ?? (library.bookmarks.isEmpty && library.guides.isNotEmpty);
    final entries = personal ? library.guides : library.bookmarks;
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
          children: [
            for (final (isCopy, label, count, icon) in [
              (
                false,
                t.bookmarks,
                library.bookmarks.length,
                Icons.star_rounded,
              ),
              (
                true,
                t.localCopies,
                library.guides.length,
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
                      _list(desk, entries, data.value, personal),
                  fallback: (_, _, _) => _list(desk, entries, null, personal),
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
  ) => ListView.separated(
    key: PageStorageKey(personal ? 'local-guides' : 'bookmarks'),
    itemCount: guides.length,
    padding: const EdgeInsets.only(bottom: 18),
    separatorBuilder: (_, _) => const SizedBox(height: 10),
    itemBuilder: (context, i) {
      final guide = guides[i];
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
                ? GuideDetails(guide, personal: true)
                : OriginalGuide(guide),
          ),
          child: Padding(
            padding: EdgeInsets.all(context.luma.padding),
            child: Row(
              children: [
                HeroIcon(guide.hero, size: 48),
                const SizedBox(width: 14),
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
                      const SizedBox(height: 4),
                      Text(
                        context.l10n.savedMeta(
                          desk.heroName(guide.hero),
                          guide.sections.length,
                        ),
                        style: context.type.bodySmall,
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
    },
  );
}
