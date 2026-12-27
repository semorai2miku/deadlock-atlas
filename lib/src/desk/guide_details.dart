import 'dart:async';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/private_build.dart';
import 'package:luma/src/desk/community_guides.dart';
import 'package:luma/src/desk/exit_safety.dart';
import 'package:luma/src/desk/guide_authors.dart';
import 'package:luma/src/desk/guide_editor.dart';
import 'package:luma/src/desk/guide_marks.dart';
import 'package:luma/src/desk/guide_order.dart';
import 'package:luma/src/desk/guide_picker.dart';
import 'package:luma/src/desk/item_details.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

enum _GroupAction { edit, up, down, remove }

/// A saved working copy can have the same ID. Resolve the author's version
/// with both the hero and the original build ID, even when a local copy exists.
class OriginalGuide extends StatelessWidget {
  const OriginalGuide(this.bookmark, {super.key});
  final SavedGuide bookmark;

  @override
  Widget build(BuildContext context) {
    Widget reader(SavedGuide guide, {Guide? source, bool cached = false}) =>
        GuideDetails(
          guide,
          key: ObjectKey(source ?? guide),
          personal: false,
          fromBookmark: true,
          cached: cached,
        );
    return QueryView<List<Guide>>(
      query: AtlasScope.read(context).api
          .publishedBuilds(bookmark.hero, [bookmark.id]),
      builder: (_, snapshot, _) {
        final current = snapshot.value
            .where(
              (guide) => guide.hero == bookmark.hero && guide.id == bookmark.id,
            )
            .firstOrNull;
        return current == null
            ? reader(bookmark, cached: true)
            : reader(SavedGuide.copy(current), source: current);
      },
      fallback: (_, error, _) => reader(bookmark, cached: error != null),
    );
  }
}

class GuideDetails extends StatefulWidget {
  const GuideDetails(
    this.guide, {
    required this.personal,
    this.newDraft = false,
    this.fromBookmark = false,
    this.catalog,
    this.cached = false,
    this.credit,
    super.key,
  });
  final SavedGuide guide;
  final bool personal;
  final bool newDraft;
  final bool fromBookmark;
  final ItemCatalog? catalog;
  final bool cached;
  final GuideCredit? credit;
  @override
  State<GuideDetails> createState() => _GuideDetailsState();
}

class _GuideDetailsState extends State<GuideDetails>
    with ExitGuard<GuideDetails> {
  @override
  ExitSafety get exitSafety => _saving
      ? ExitSafety.busy
      : _modified
      ? ExitSafety.unsaved
      : ExitSafety.ready;

  late final _groups = widget.guide.sections
      .map((s) => s.withItems([...s.items]))
      .toList();
  late final _note = TextEditingController(text: widget.guide.note);
  late final _name = TextEditingController(text: widget.guide.name);
  late List<GuideStep> _steps = widget.guide.steps;
  late bool _legacy = widget.guide.hasLegacyOrder;
  late bool _modified = widget.newDraft;
  bool _saving = false;
  bool? _showOptional;

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  SavedGuide _snapshot() => SavedGuide(
    widget.guide.hero,
    widget.guide.id,
    _name.text,
    _note.text,
    [for (final g in _groups) g.withItems(List.unmodifiable(g.items))],
    author: widget.guide.author,
    unlocks: _legacy
        ? widget.guide.unlocks
        : [
            for (final step in _steps)
              if (step.cost == 0) step.skill,
          ],
    levels: _legacy
        ? widget.guide.levels
        : [
            for (final step in _steps)
              if (step.cost > 0) step.skill,
          ],
    steps: _steps,
  );

  void _edit(VoidCallback update) {
    if (!mounted || _saving) return;
    setState(() {
      update();
      _modified = true;
    });
  }

  void _markChanged(String _) {
    if (!_modified) setState(() => _modified = true);
  }

  Future<void> _transfer(ItemCatalog catalog) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await addPrivateGuide(context, _snapshot(), catalog);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _persist({bool remove = false}) async {
    if (_saving) return;
    final desk = AtlasScope.read(context);
    if (!remove && _name.text.trim().isEmpty) {
      notifyUser(context, context.l10n.nameRequired);
      return;
    }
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
    final snapshot = _snapshot();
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
          : context.l10n.savedAsCopy,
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
    final wide = MediaQuery.sizeOf(context).width >= 720;
    return PopScope<void>(
      canPop: !_modified && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: PageRouteFrame(
        title:
            '${desk.heroName(entry.hero)} · ${editable ? context.l10n.myBuilds : context.l10n.communityBuilds}',
        onBack: _leave,
        action: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!editable) BookmarkBuild(entry, label: wide),
            if (editable && existing != null)
              IconButton(
                onPressed: _saving ? null : () => _persist(remove: true),
                tooltip: context.l10n.deleteLocal,
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            if (!editable && existing != null && widget.fromBookmark)
              FilledButton.tonal(
                onPressed: null,
                child: Text(context.l10n.copyExists),
              )
            else if (!editable && existing != null)
              FilledButton.tonal(
                onPressed: () =>
                    pushPage(context, GuideDetails(existing, personal: true)),
                child: Text(context.l10n.editCopy),
              )
            else
              FilledButton(
                onPressed: _saving ? null : () => _persist(),
                child: Text(
                  editable ? context.l10n.saveChanges : context.l10n.save,
                ),
              ),
          ],
        ),
        body: CustomScrollView(
          key: const Key('guide-scroll'),
          scrollCacheExtent: const ScrollCacheExtent.pixels(84),
          slivers: [
            SliverToBoxAdapter(
              child: LumaPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (editable)
                      TextField(
                        key: const Key('guide-name'),
                        controller: _name,
                        enabled: !_saving,
                        style: context.type.titleMedium,
                        onChanged: _markChanged,
                        decoration: InputDecoration(
                          labelText: context.l10n.buildName,
                        ),
                      )
                    else
                      SelectableText(
                        entry.name,
                        style: context.type.titleLarge,
                      ),
                    if (widget.cached)
                      Text(
                        context.l10n.cachedOriginal,
                        style: context.type.bodySmall,
                      ),
                    if (entry.id > 0) ...[
                      const SizedBox(height: 6),
                      if (entry.author case final author?) ...[
                        if (editable)
                          Text(
                            context.l10n.guideOriginalAuthor,
                            style: context.type.labelMedium,
                          ),
                        if (widget.credit?.rank != null &&
                            widget.credit?.name != null)
                          GuideByline(entry.hero, author, widget.credit)
                        else
                          GuideAuthors(
                            {author},
                            builder: (data) =>
                                GuideByline(entry.hero, author, data[author]),
                          ),
                      ],
                      GuideIdButton(entry.id, original: editable),
                    ],
                    if (editable) ...[
                      const SizedBox(height: 16),
                      TextField(
                        key: const Key('guide-note'),
                        controller: _note,
                        maxLines: 5,
                        minLines: 2,
                        enabled: !_saving,
                        onChanged: _markChanged,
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
            ),
            SliverToBoxAdapter(child: SizedBox(height: context.luma.gap)),
            if (widget.catalog case final catalog?)
              _sections(context, catalog)
            else
              QueryView<ItemCatalog>(
                query: desk.api.items(),
                builder: (context, data, _) => _sections(context, data.value),
                fallback: (context, error, retry) => error == null
                    ? const SliverToBoxAdapter(child: LinearProgressIndicator())
                    : _sections(context, null, retry: retry),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 26)),
          ],
        ),
      ),
    );
  }

  Future<void> _group([int? index]) async {
    final group = await editGroup(
      context,
      existing: index == null ? null : _groups[index],
      number: (index ?? _groups.length) + 1,
    );
    if (group == null) return;
    _edit(() {
      if (index == null) {
        _groups.add(group);
      } else {
        _groups[index] = group;
      }
    });
  }

  Future<void> _choose(int index, ItemCatalog catalog) async {
    final ids = _groups[index].items;
    final items = await showDialog<List<int>>(
      context: context,
      builder: (_) => GuidePicker(catalog: catalog, existing: ids),
    );
    if (items != null) _edit(() => ids.addAll(items));
  }

  Future<void> _action(int index, _GroupAction action) async {
    final t = context.l10n;
    switch (action) {
      case _GroupAction.edit:
        await _group(index);
      case _GroupAction.up:
        _edit(() => _groups.insert(index - 1, _groups.removeAt(index)));
      case _GroupAction.down:
        _edit(() => _groups.insert(index + 1, _groups.removeAt(index)));
      case _GroupAction.remove:
        if (_groups[index].items.isEmpty ||
            await ask(
              context,
              t.deleteGroup,
              t.deleteGroupQuestion,
              t.delete,
            )) {
          _edit(() => _groups.removeAt(index));
        }
    }
  }

  Widget _tools(int index, ItemCatalog? catalog) {
    final group = _groups[index];
    final t = context.l10n;
    final title = group.name.isEmpty ? t.groupNumber(index + 1) : group.name;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          key: ValueKey('add-items-$index'),
          tooltip: t.addItems,
          onPressed:
              _saving ||
                  catalog == null ||
                  group.items.length >= PrivateBuild.maxGroupItems
              ? null
              : () => _choose(index, catalog),
          icon: const Icon(Icons.add_rounded),
        ),
        PopupMenuButton<_GroupAction>(
          key: ValueKey('group-menu-$index'),
          enabled: !_saving,
          tooltip: t.changeGroup,
          icon: const Icon(Icons.more_horiz_rounded),
          onSelected: (value) => _action(index, value),
          itemBuilder: (_) => [
            PopupMenuItem(value: _GroupAction.edit, child: Text(t.editGroup)),
            if (index > 0)
              PopupMenuItem(
                value: _GroupAction.up,
                child: Text(t.moveUp(title)),
              ),
            if (index + 1 < _groups.length)
              PopupMenuItem(
                value: _GroupAction.down,
                child: Text(t.moveDown(title)),
              ),
            PopupMenuItem(
              value: _GroupAction.remove,
              child: Text(t.deleteGroup),
            ),
          ],
        ),
      ],
    );
  }

  void _move(List<int> items, int index, int offset) {
    _edit(() => items.insert(index + offset, items.removeAt(index)));
  }

  Widget _sections(
    BuildContext context,
    ItemCatalog? catalog, {
    VoidCallback? retry,
  }) {
    final desk = AtlasScope.of(context);
    final editable = widget.personal;
    // 分组在进入视口时才构建装备与操作控件，离屏后由编辑状态保存内容。
    return SliverList.list(
      children: [
        if (retry != null)
          TextButton(onPressed: retry, child: Text(context.l10n.itemsMissing)),
        if (editable)
          Padding(
            padding: EdgeInsets.only(bottom: context.luma.gap),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                if (desk.drafts != null)
                  FilledButton.tonalIcon(
                    key: const Key('export-guide'),
                    onPressed: _saving || catalog == null
                        ? null
                        : () => _transfer(catalog),
                    icon: const Icon(Icons.sports_esports_outlined),
                    label: Text(context.l10n.exportBuild),
                  ),
                OutlinedButton.icon(
                  key: const Key('add-group'),
                  onPressed: _saving || _groups.length >= PrivateBuild.maxGroups
                      ? null
                      : _group,
                  icon: const Icon(Icons.create_new_folder_outlined),
                  label: Text(context.l10n.addGroup),
                ),
              ],
            ),
          ),
        if (catalog != null &&
            (!editable || _legacy) &&
            (widget.guide.unlocks.isNotEmpty || widget.guide.levels.isNotEmpty))
          Padding(
            padding: EdgeInsets.only(bottom: context.luma.gap),
            child: GuideSkills(widget.guide, catalog),
          ),
        if (!editable &&
            _groups.any((g) => g.optional) &&
            _groups.any((g) => !g.optional))
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final (filter, title) in <(bool?, String)>[
                  (null, context.l10n.sectionFilterAll),
                  (false, context.l10n.standardGear),
                  (true, context.l10n.optionalGroup),
                ])
                  ChoiceChip(
                    key: ValueKey('equipment-kind-$filter'),
                    label: Text(title),
                    selected: _showOptional == filter,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _showOptional = filter),
                  ),
              ],
            ),
          ),
        for (final (index, group) in _groups.indexed)
          if (_showOptional == null || _showOptional == group.optional)
            Padding(
              key: ValueKey('equipment-section-$index'),
              padding: EdgeInsets.only(bottom: context.luma.gap),
              child: LumaPanel(
                title: group.name.isEmpty ? context.l10n.equipment : group.name,
                padding: group.items.isEmpty && group.note.isEmpty
                    ? EdgeInsets.fromLTRB(
                        context.luma.padding,
                        14,
                        context.luma.padding,
                        0,
                      )
                    : null,
                trailing: editable
                    ? _tools(index, catalog)
                    : EquipmentKindBadge(group.optional),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (editable)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: EquipmentKindBadge(group.optional),
                      ),
                    if (group.note.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: SelectableText(group.note),
                      ),
                    if (group.items.isNotEmpty)
                      LayoutBuilder(
                        builder: (context, box) {
                          const gap = 10.0;
                          final minWidth = editable ? 250 : 172;
                          final columns =
                              ((box.maxWidth + gap) / (minWidth + gap))
                                  .floor()
                                  .clamp(1, 6);
                          final width =
                              (box.maxWidth - (columns - 1) * gap) / columns;
                          return Wrap(
                            spacing: gap,
                            runSpacing: gap,
                            children: [
                              for (var i = 0; i < group.items.length; i++)
                                SizedBox(
                                  width: width,
                                  child: _entry(
                                    context,
                                    catalog,
                                    group.items,
                                    i,
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
        if (editable && catalog != null)
          GuideOrder(
            hero: desk.heroes[widget.guide.hero],
            catalog: catalog,
            steps: _steps,
            legacy: _legacy,
            onChanged: _saving
                ? null
                : (steps) => _edit(() {
                    _legacy = false;
                    _steps = steps;
                  }),
          ),
      ],
    );
  }

  Widget _entry(
    BuildContext context,
    ItemCatalog? catalog,
    List<int> items,
    int i,
  ) {
    final id = items[i];
    final item = catalog?.byId[id];
    final editable = widget.personal;
    Widget action(
      String label,
      IconData icon,
      VoidCallback? onPressed, {
      double size = 21,
    }) {
      final child = SizedBox(
        width: 36,
        height: 44,
        child: Icon(
          icon,
          size: size,
          color: onPressed == null
              ? context.colors.onSurface.withValues(alpha: .3)
              : context.colors.onSurfaceVariant,
        ),
      );
      if (onPressed == null) return child;
      return Tooltip(
        message: label,
        child: InkResponse(radius: 18, onTap: onPressed, child: child),
      );
    }

    return Material(
      color: context.luma.inset,
      borderRadius: BorderRadius.circular(12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (editable)
            action(
              context.l10n.buyEarlier,
              Icons.chevron_left,
              _saving || i == 0 ? null : () => _move(items, i, -1),
            ),
          Expanded(
            child: InkWell(
              onTap: item == null
                  ? null
                  : () => showItem(context, item, catalog: catalog),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 10,
                ),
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (editable)
            action(
              context.l10n.buyLater,
              Icons.chevron_right,
              _saving || i + 1 == items.length
                  ? null
                  : () => _move(items, i, 1),
            ),
          if (editable)
            action(
              context.l10n.removeItem,
              Icons.close_rounded,
              _saving ? null : () => _edit(() => items.removeAt(i)),
              size: 17,
            ),
        ],
      ),
    );
  }
}
