import 'dart:async';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/desk/community_guides.dart';
import 'package:luma/src/desk/item_details.dart';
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
          trailing: FilterChip(
            key: const Key('saved-guides'),
            showCheckmark: false,
            avatar: Icon(
              saved ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded,
              size: 18,
            ),
            label: Text(context.l10n.favorites),
            selected: saved,
            onSelected: (enabled) =>
                enabled ? desk.showSavedGuides() : desk.showBuilds(active),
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
                  onSelect: (guide) => pushPage(
                    context,
                    GuideDetails(SavedGuide.copy(guide), personal: false),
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

class GuideDetails extends StatefulWidget {
  const GuideDetails(this.guide, {required this.personal, super.key});
  final SavedGuide guide;
  final bool personal;
  @override
  State<GuideDetails> createState() => _GuideDetailsState();
}

class _GuideDetailsState extends State<GuideDetails> {
  late final _groups = widget.guide.sections
      .map((s) => s.withItems([...s.items]))
      .toList();
  late final _note = TextEditingController(text: widget.guide.note);
  bool _saving = false;
  bool _modified = false;
  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _persist({bool remove = false}) async {
    final desk = AtlasScope.of(context);
    final entry = widget.guide;
    if (remove &&
        !await ask(
          context,
          context.l10n.deleteBuildTitle,
          context.l10n.deleteBuildDetails,
          context.l10n.delete,
        )) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    final snapshot = SavedGuide(
      entry.hero,
      entry.id,
      entry.name,
      _note.text,
      [for (final g in _groups) g.withItems(List.unmodifiable(g.items))],
      unlocks: entry.unlocks,
      levels: entry.levels,
      steps: entry.steps,
    );
    final ok = await desk.change((l) => l.put(snapshot, remove: remove));
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) _modified = false;
    });
    if (!ok) {
      notifyUser(context, context.l10n.saveError);
      return;
    }
    notifyUser(
      context,
      remove
          ? context.l10n.localDeleted
          : widget.personal
          ? context.l10n.changesSaved
          : context.l10n.savedToFavorites,
    );
    if (remove) Navigator.pop(context);
  }

  Future<void> _leave() async {
    if (_saving) return;
    if (_modified &&
        !await ask(
          context,
          context.l10n.discardTitle,
          context.l10n.unsavedBuild,
          context.l10n.discard,
        )) {
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final entry = widget.guide;
    final existing = desk.library.find(entry.hero, entry.id);
    final editable = widget.personal;
    return PopScope<void>(
      canPop: !_modified && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: PageRouteFrame(
        title:
            '${desk.heroName(entry.hero)} · ${editable ? context.l10n.myBuilds : context.l10n.communityBuilds}',
        onBack: _leave,
        action: Wrap(
          children: [
            if (editable)
              IconButton(
                onPressed: _saving ? null : () => _persist(remove: true),
                tooltip: context.l10n.deleteLocal,
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            if (!editable && existing != null)
              FilledButton.tonal(
                onPressed: () =>
                    pushPage(context, GuideDetails(existing, personal: true)),
                child: Text(context.l10n.editCopy),
              )
            else
              FilledButton(
                onPressed: _saving ? null : () => _persist(),
                child: Text(
                  editable ? context.l10n.saveChanges : context.l10n.saveHere,
                ),
              ),
          ],
        ),
        body: ReadingPage(
          children: [
            LumaPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(entry.name, style: context.type.titleLarge),
                  if (entry.id > 0) ...[
                    const SizedBox(height: 6),
                    GuideIdButton(entry.id, original: editable),
                  ],
                  if (editable) ...[
                    const SizedBox(height: 16),
                    TextField(
                      controller: _note,
                      maxLines: 5,
                      minLines: 2,
                      enabled: !_saving,
                      onChanged: (_) {
                        if (!_modified) setState(() => _modified = true);
                      },
                      decoration: InputDecoration(
                        labelText: context.l10n.myNotes,
                      ),
                    ),
                  ] else if (entry.note.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SelectableText(entry.note),
                  ],
                ],
              ),
            ),
            SizedBox(height: context.luma.gap),
            QueryView<ItemCatalog>(
              query: desk.api.items(),
              builder: (context, data, _) => _sections(context, data.value),
              fallback: (context, error, retry) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (error == null)
                    const LinearProgressIndicator()
                  else
                    TextButton(
                      onPressed: retry,
                      child: Text(context.l10n.itemsMissing),
                    ),
                  _sections(context, null),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _move(List<int> items, int index, int offset) {
    setState(() {
      final value = items.removeAt(index);
      items.insert(index + offset, value);
      _modified = true;
    });
  }

  Widget _sections(BuildContext context, ItemCatalog? catalog) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (catalog != null &&
          (widget.guide.unlocks.isNotEmpty || widget.guide.levels.isNotEmpty))
        Padding(
          padding: EdgeInsets.only(bottom: context.luma.gap),
          child: GuideSkills(widget.guide, catalog),
        ),
      for (final group in _groups)
        Padding(
          padding: EdgeInsets.only(bottom: context.luma.gap),
          child: LumaPanel(
            title: group.name.isEmpty ? context.l10n.equipment : group.name,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (group.note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(group.note),
                  ),
                Wrap(
                  spacing: 9,
                  runSpacing: 10,
                  children: [
                    for (var i = 0; i < group.items.length; i++)
                      _entry(context, catalog, group.items, i),
                  ],
                ),
              ],
            ),
          ),
        ),
    ],
  );
  Widget _entry(
    BuildContext context,
    ItemCatalog? catalog,
    List<int> items,
    int i,
  ) {
    final id = items[i];
    final item = catalog?.byId[id];
    final editable = widget.personal;
    return Material(
      color: context.luma.inset,
      borderRadius: BorderRadius.circular(12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (editable)
            IconButton(
              tooltip: context.l10n.buyEarlier,
              icon: const Icon(Icons.chevron_left),
              onPressed: _saving || i == 0 ? null : () => _move(items, i, -1),
            ),
          Flexible(
            child: InkWell(
              onTap: item == null
                  ? null
                  : () => showItem(context, item, catalog: catalog),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${i + 1}', style: context.type.bodySmall),
                    const SizedBox(width: 8),
                    ItemIcon(item, size: 32),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        item?.name ?? '#$id',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (editable)
            IconButton(
              tooltip: context.l10n.buyLater,
              icon: const Icon(Icons.chevron_right),
              onPressed: _saving || i + 1 == items.length
                  ? null
                  : () => _move(items, i, 1),
            ),
        ],
      ),
    );
  }
}
