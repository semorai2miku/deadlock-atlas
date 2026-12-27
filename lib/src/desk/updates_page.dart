import 'dart:async';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/updates.dart';
import 'package:luma/src/desk/journal_controller.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/update_reader.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class UpdatesPage extends StatefulWidget {
  const UpdatesPage({super.key});
  @override
  State<UpdatesPage> createState() => _UpdatesPageState();
}

class _UpdatesPageState extends State<UpdatesPage> {
  Uri? _selection;
  String _keyword = '';
  Journal? _source;
  List<GameUpdate> _filtered = const [];

  List<GameUpdate> _records(Journal journal) {
    if (_keyword.isEmpty) return journal.official;
    if (_source == journal) return _filtered;
    _source = journal;
    // Match both translations without allocating a lowercase copy of each article.
    final phrase = RegExp(RegExp.escape(_keyword), caseSensitive: false);
    bool matches(GameUpdate? item) =>
        item != null &&
        (phrase.hasMatch(item.title) || phrase.hasMatch(item.text));
    return _filtered = [
      for (final entry in journal.official)
        if (matches(entry) || matches(journal.translation(entry))) entry,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final book = AtlasScope.read(context).updates;
    return ListenableBuilder(
      listenable: book,
      builder: (context, _) => _page(context, book),
    );
  }

  Widget _page(BuildContext context, JournalController book) {
    final journal = book.journal;
    final all = journal.official;
    final records = _records(journal);
    final selected =
        records.where((r) => r.link == _selection).firstOrNull ??
        records.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHead(
          context.l10n.patchNotes,
          trailing: IconButton(
            tooltip: context.l10n.refreshNews,
            icon: const Icon(Icons.refresh_rounded),
            onPressed: book.checking ? null : () => unawaited(book.check()),
          ),
        ),
        TextField(
          key: const Key('update-search'),
          decoration: InputDecoration(
            prefixIcon: Icon(Icons.search_rounded),
            hintText: context.l10n.newsSearch,
            suffixText: _keyword.isEmpty
                ? null
                : context.l10n.newsCount(records.length),
            isDense: true,
          ),
          onChanged: (value) {
            final query = value.trim();
            if (query == _keyword) return;
            setState(() {
              _keyword = query;
              _source = null;
              _filtered = const [];
              _selection = null;
            });
          },
        ),
        const SizedBox(height: 12),
        _SyncLabel(book),
        Expanded(
          child: selected == null
              ? Center(
                  child: SingleChildScrollView(
                    child: book.checking && all.isEmpty
                        ? const CircularProgressIndicator()
                        : LumaStatus.empty(
                            title: _keyword.isNotEmpty
                                ? context.l10n.noSearchResults
                                : context.l10n.noCachedNotes,
                          ),
                  ),
                )
              : LumaResponsive(
                  select: (width) => width >= 740,
                  builder: (wide) {
                    final list = ListView.builder(
                      key: ValueKey(_keyword),
                      padding: EdgeInsets.only(
                        bottom: 16 + MediaQuery.paddingOf(context).bottom,
                      ),
                      itemCount: records.length,
                      itemBuilder: (context, index) {
                        final entry = records[index];
                        return UpdateTile(
                          entry,
                          translated: context.isEnglish
                              ? null
                              : journal.translation(entry),
                          selected: wide && entry.link == selected.link,
                          onTap: wide
                              ? () => setState(() => _selection = entry.link)
                              : null,
                        );
                      },
                    );
                    if (!wide) return list;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(flex: 34, child: list),
                        SizedBox(width: context.luma.gap),
                        Expanded(
                          flex: 66,
                          child: Padding(
                            padding: EdgeInsets.only(bottom: context.luma.gap),
                            child: LumaPanel(
                              padding: EdgeInsets.zero,
                              child: Expanded(
                                child: UpdateReader(
                                  selected,
                                  key: ValueKey(selected.link),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _SyncLabel extends StatelessWidget {
  const _SyncLabel(this.book);
  final JournalController book;

  @override
  Widget build(BuildContext context) {
    final status = <String>[
      if (book.storageError)
        context.l10n.storageError
      else if (book.checking)
        context.l10n.checking
      else if (book.officialError != null && book.chineseError != null)
        context.l10n.offlineNotes
      else if (!context.isEnglish && book.chineseError != null)
        context.l10n.steamNewsError
      else if (book.officialError != null)
        context.l10n.versionListError,
    ];
    if (status.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        status.single,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: context.type.bodySmall,
      ),
    );
  }
}

/// 首页和官方时间线共享同一条目和阅读器。
class UpdateTile extends StatelessWidget {
  const UpdateTile(
    this.entry, {
    this.translated,
    this.selected = false,
    this.onTap,
    super.key,
  });
  final GameUpdate entry;
  final GameUpdate? translated;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final date = entry.published.toLocal();
    final label = translated != null || entry.chinese
        ? context.l10n.officialChinese
        : entry.source.label(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: selected ? context.luma.selection : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: ValueKey('update-${entry.link}'),
          onTap: () {
            if (onTap != null) {
              onTap!();
            } else {
              pushPage(
                context,
                PageRouteFrame(
                  title: context.l10n.patchDetails,
                  body: UpdateReader(entry),
                ),
              );
            }
          },
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 54,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${two(date.month)}-${two(date.day)}',
                        style: context.type.labelLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: selected
                              ? context.colors.primary
                              : context.colors.onSurface,
                        ),
                      ),
                      Text('${date.year}', style: context.type.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (translated ?? entry).title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.type.titleSmall,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        label,
                        style: context.type.bodySmall?.copyWith(
                          color: translated != null || entry.chinese
                              ? context.colors.primary
                              : context.colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class HomeUpdates extends StatelessWidget {
  const HomeUpdates({super.key});
  @override
  Widget build(BuildContext context) {
    final book = AtlasScope.read(context).updates;
    return ListenableBuilder(
      listenable: book,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (book.journal.official.isEmpty)
            Text(
              book.checking
                  ? context.l10n.checkingUpdates
                  : context.l10n.noNews,
            ),
          for (final entry in book.journal.official.take(3))
            UpdateTile(
              entry,
              translated: context.isEnglish
                  ? null
                  : book.journal.translation(entry),
            ),
          if (book.officialError != null && book.chineseError != null)
            Text(context.l10n.savedNewsOnly, style: context.type.bodySmall),
        ],
      ),
    );
  }
}
