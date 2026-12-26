import 'dart:async';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/desk/catalog_page.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

class GuidesPage extends StatefulWidget {
  const GuidesPage({super.key});
  @override
  State<GuidesPage> createState() => _GuidesPageState();
}

class _GuidesPageState extends State<GuidesPage> {
  bool _saved = false;
  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final active = desk.selectedHero;
    final heroes = desk.heroes;
    final local = desk.library.guides;
    final saved = _saved && desk.guideRequest == _lastSelection;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHead(
          '出装',
          trailing: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('社区方案')),
              ButtonSegment(value: true, label: Text('我的出装')),
            ],
            selected: {saved},
            onSelectionChanged: (v) => setState(() {
              _saved = v.first;
              _lastSelection = desk.guideRequest;
            }),
          ),
        ),
        if (!saved) ...[
          Row(
            children: [
              HeroIcon(active, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButton<int>(
                  isExpanded: true,
                  menuMaxHeight: 420,
                  underline: const SizedBox.shrink(),
                  value: heroes.containsKey(active) ? active : null,
                  hint: Text(desk.heroName(active)),
                  items: [
                    for (final hero in heroes.values)
                      DropdownMenuItem(value: hero.id, child: Text(hero.name)),
                  ],
                  onChanged: (id) {
                    if (id != null) desk.showBuilds(id);
                  },
                ),
              ),
            ],
          ),
          SizedBox(height: context.luma.gap),
        ],
        Expanded(
          child: saved
              ? local.isEmpty
                    ? const Center(
                        child: SingleChildScrollView(
                          child: LumaStatus.empty(
                            title: '还没有保存的方案',
                            message: '从社区方案保存一份副本，就能在本机调整顺序和备注。',
                          ),
                        ),
                      )
                    : ReadingPage(
                        children: [
                          for (final guide in local)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: LumaPanel(
                                child: LumaTile(
                                  icon: Icons.bookmark_rounded,
                                  title: guide.name,
                                  subtitle:
                                      '${desk.heroName(guide.hero)}  ·  ${guide.sections.length} 组装备',
                                  onTap: () => pushPage(
                                    context,
                                    GuideDetails(guide, personal: true),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      )
              : QueryView<List<Guide>>(
                  query: desk.api.builds(active),
                  builder: (context, data, reload) {
                    return ReadingPage(
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('按每周收藏量排序', style: context.type.titleSmall),
                            IconButton(
                              tooltip: '刷新社区方案',
                              onPressed: data.refreshing ? null : reload,
                              icon: const Icon(Icons.refresh_rounded),
                            ),
                          ],
                        ),
                        if (data.value.isEmpty)
                          const LumaPanel(
                            child: LumaStatus.empty(title: '这个英雄暂时没有可用方案'),
                          ),
                        for (final guide in data.value)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: LumaPanel(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => pushPage(
                                  context,
                                  GuideDetails(
                                    SavedGuide.copy(guide),
                                    personal: false,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 8,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              guide.title.isEmpty
                                                  ? '出装 #${guide.id}'
                                                  : guide.title,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: context.type.titleMedium,
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              '每周收藏 ${amount(guide.favorites)}  ·  ${guide.sections.length} 组装备  ·  ${guide.updated == null ? '暂无日期' : '${dateText(guide.updated!, withYear: true)} 更新'}',
                                              style: context.type.bodySmall,
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (desk.library.find(active, guide.id) !=
                                          null)
                                        Icon(
                                          Icons.bookmark_rounded,
                                          color: context.colors.primary,
                                        ),
                                      const SizedBox(width: 12),
                                      const Icon(Icons.chevron_right_rounded),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        SyncLine(data),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }

  int _lastSelection = 0;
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
      .map((s) => GuideSection(s.name, [...s.items], s.note))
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
    if (remove && !await ask(context, '删除本地出装？', '个人调整和备注将一并删除。', '删除')) return;
    if (!mounted) return;
    setState(() => _saving = true);
    final snapshot = SavedGuide(entry.hero, entry.id, entry.name, _note.text, [
      for (final g in _groups)
        GuideSection(g.name, List.unmodifiable(g.items), g.note),
    ]);
    final ok = await desk.change((l) => l.put(snapshot, remove: remove));
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) _modified = false;
    });
    if (!ok) {
      notifyUser(context, '无法保存，请稍后重试');
      return;
    }
    notifyUser(
      context,
      remove
          ? '已删除本机副本'
          : widget.personal
          ? '已保存修改'
          : '已保存到「我的出装」',
    );
    if (remove) Navigator.pop(context);
  }

  Future<void> _leave() async {
    if (_saving) return;
    if (_modified &&
        !await ask(context, '放弃未保存的修改？', '购买顺序和备注还没有保存。', '放弃修改')) {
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
        title: '${desk.heroName(entry.hero)} · ${editable ? '我的出装' : '社区出装'}',
        onBack: _leave,
        action: Wrap(
          children: [
            if (editable)
              IconButton(
                onPressed: _saving ? null : () => _persist(remove: true),
                tooltip: '删除本机副本',
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            if (!editable && existing != null)
              FilledButton.tonal(
                onPressed: () =>
                    pushPage(context, GuideDetails(existing, personal: true)),
                child: const Text('编辑我的副本'),
              )
            else
              FilledButton(
                onPressed: _saving ? null : () => _persist(),
                child: Text(editable ? '保存修改' : '保存到本机'),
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
                  const SizedBox(height: 6),
                  SelectableText(
                    '出装 ID  ${entry.id}',
                    style: context.type.bodySmall,
                  ),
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
                      decoration: const InputDecoration(labelText: '我的备注'),
                    ),
                    const SizedBox(height: 10),
                    Text('用装备两侧的箭头调整组内购买顺序。', style: context.type.bodySmall),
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
                      child: const Text('装备名称暂时不可用，点击重试'),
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
      for (final group in _groups)
        Padding(
          padding: EdgeInsets.only(bottom: context.luma.gap),
          child: LumaPanel(
            title: group.name.isEmpty ? '装备' : group.name,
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
              tooltip: '提前购买',
              icon: const Icon(Icons.chevron_left),
              onPressed: _saving || i == 0 ? null : () => _move(items, i, -1),
            ),
          Flexible(
            child: InkWell(
              onTap: item == null ? null : () => showItem(context, item),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${i + 1}', style: context.type.bodySmall),
                    const SizedBox(width: 8),
                    AtlasImage(item?.image, size: 32, label: item?.name ?? '?'),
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
              tooltip: '延后购买',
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
