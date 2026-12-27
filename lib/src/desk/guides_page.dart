import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/desk/community_guides.dart';
import 'package:luma/src/desk/guide_details.dart';
import 'package:luma/src/desk/guide_editor.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class GuidesPage extends StatelessWidget {
  const GuidesPage({super.key});
  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final active = desk.selectedHero;
    final saved = desk.personalGuides;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHead(
          context.l10n.communityBuilds,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton.filledTonal(
                key: const Key('new-guide'),
                tooltip: context.l10n.newBuild,
                onPressed: desk.heroes.isEmpty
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
              ),
              const SizedBox(width: 8),
              FilterChip(
                key: const Key('saved-guides'),
                showCheckmark: false,
                avatar: Icon(
                  saved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_outline_rounded,
                  size: 18,
                ),
                label: Text(context.l10n.favorites),
                selected: saved,
                onSelected: (enabled) =>
                    enabled ? desk.showSavedGuides() : desk.showBuilds(active),
              ),
            ],
          ),
        ),
        Expanded(
          child: saved
              ? _SavedGuides(
                  onSelect: (entry) =>
                      pushPage(context, GuideDetails(entry, personal: true)),
                )
              : CommunityGuides(
                  hero: active,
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
    );
  }
}

class _SavedGuides extends StatelessWidget {
  const _SavedGuides({required this.onSelect});
  final ValueChanged<SavedGuide> onSelect;

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final saved = desk.library.guides;
    if (saved.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: Column(
            children: [
              LumaStatus.empty(title: context.l10n.noSavedGuides),
              FilledButton.tonalIcon(
                onPressed: () => desk.showBuilds(desk.selectedHero),
                icon: const Icon(Icons.layers_outlined),
                label: Text(context.l10n.browseCommunity),
              ),
            ],
          ),
        ),
      );
    }
    return QueryView<ItemCatalog>(
      query: desk.api.items(),
      builder: (_, data, _) => _list(desk, saved, data.value),
      fallback: (_, _, _) => _list(desk, saved, null),
    );
  }

  Widget _list(
    AtlasState desk,
    List<SavedGuide> guides,
    ItemCatalog? catalog,
  ) => ListView.separated(
    itemCount: guides.length,
    padding: const EdgeInsets.only(bottom: 18),
    separatorBuilder: (_, _) => const SizedBox(height: 10),
    itemBuilder: (context, i) {
      final guide = guides[i];
      final first = guide.sections.expand((s) => s.items).toSet().take(8);
      return LumaPanel(
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: () => onSelect(guide),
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
                      if (catalog != null && first.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 5,
                          runSpacing: 5,
                          children: [
                            for (final id in first)
                              if (catalog.byId[id] case final item?)
                                Tooltip(
                                  message: item.name,
                                  child: ItemIcon(item, size: 32, radius: 8),
                                ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      );
    },
  );
}
