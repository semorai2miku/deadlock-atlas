import 'dart:async';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/updates.dart';
import 'package:luma/src/desk/journal_controller.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/update_reader.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

class UpdatesPage extends StatefulWidget {
  const UpdatesPage({super.key});
  @override
  State<UpdatesPage> createState() => _UpdatesPageState();
}

class _UpdatesPageState extends State<UpdatesPage> {
  bool _chinese = false;
  Uri? _selection;
  String _keyword = '';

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
    final all = _chinese ? journal.chinese : journal.official;
    bool matches(GameUpdate? item) =>
        item != null &&
        (item.title.toLowerCase().contains(_keyword) ||
            item.content.toLowerCase().contains(_keyword));
    final records = _keyword.isEmpty
        ? all
        : all
              .where(
                (entry) =>
                    matches(entry) || matches(journal.translation(entry)),
              )
              .toList();
    final selected =
        records.where((r) => r.link == _selection).firstOrNull ??
        records.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHead(
          '更新日志',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_chinese && journal.chinese.isNotEmpty && book.pending > 0)
                TextButton.icon(
                  key: const Key('archive-history'),
                  onPressed: book.checking
                      ? null
                      : book.savingHistory
                      ? book.stopSaving
                      : () => unawaited(book.saveHistory()),
                  icon: Icon(
                    book.savingHistory
                        ? Icons.pause_rounded
                        : Icons.download_rounded,
                    size: 18,
                  ),
                  label: Text(book.savingHistory ? '暂停保存' : '保存历史正文'),
                ),
              IconButton(
                tooltip: '检查公告更新',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: book.checking || book.savingHistory
                    ? null
                    : () => unawaited(book.check()),
              ),
            ],
          ),
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('官方日志')),
                ButtonSegment(value: true, label: Text('中文专栏')),
              ],
              selected: {_chinese},
              onSelectionChanged: (v) => setState(() {
                _chinese = v.single;
                _selection = null;
                _keyword = '';
              }),
            ),
            SizedBox(
              width: 270,
              child: TextField(
                key: ValueKey(_chinese),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: '搜索标题和本地正文',
                  isDense: true,
                ),
                onChanged: (value) => setState(() {
                  _keyword = value.trim().toLowerCase();
                  _selection = null;
                }),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: _SyncLabel(book, chinese: _chinese, count: records.length),
        ),
        Expanded(
          child: selected == null
              ? Center(
                  child: SingleChildScrollView(
                    child: book.checking && all.isEmpty
                        ? const CircularProgressIndicator()
                        : LumaStatus.empty(
                            title: _keyword.isNotEmpty ? '没有找到相关内容' : '暂无本地日志',
                            message: _keyword.isNotEmpty
                                ? '试试其他英雄名或物品名称。'
                                : '联网后可重新检查公告。',
                          ),
                  ),
                )
              : LumaResponsive(
                  select: (width) => width >= 740,
                  builder: (wide) {
                    final list = ListView.builder(
                      key: ValueKey((_chinese, _keyword)),
                      padding: EdgeInsets.only(right: wide ? 9 : 0, bottom: 16),
                      itemCount: records.length,
                      itemBuilder: (context, index) {
                        final entry = records[index];
                        return UpdateTile(
                          entry,
                          translated: journal.translation(entry),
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
  const _SyncLabel(this.book, {required this.chinese, required this.count});
  final JournalController book;
  final bool chinese;
  final int count;

  @override
  Widget build(BuildContext context) {
    final total = book.journal.chinese.length;
    final status = <String>[
      '$count 条',
      if (chinese && total > 0) '已保存 ${total - book.pending}/$total 篇正文',
      if (book.storageError)
        '本地存储异常'
      else if (book.checking)
        '检查更新中'
      else if (book.officialError != null)
        '${messageFor(book.officialError!)}，显示本机记录'
      else if (chinese && book.historyPaused)
        '保存已暂停，可稍后继续'
      else if (chinese && book.chineseError != null)
        '中文专栏暂不可用'
      else if (chinese && book.journal.needsChinese)
        '等待中文更新'
      else if (book.checkedAt != null)
        '上次检查 ${dateText(book.checkedAt!)}',
    ];
    return Text(
      status.join('  ·  '),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: context.type.bodySmall,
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
    final label = entry.chinese
        ? (entry.complete ? '中文已保存' : '专栏摘要')
        : translated == null
        ? entry.source.label
        : '${entry.source.label}  ·  ${translated!.complete ? '有中文' : '中文摘要'}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: selected ? context.luma.selection : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: ValueKey('update-${entry.link}'),
          onTap: () {
            final book = AtlasScope.read(context).updates;
            if (!entry.complete) unawaited(book.download(entry));
            if (onTap != null) {
              onTap!();
            } else {
              pushPage(
                context,
                PageRouteFrame(title: '更新详情', body: UpdateReader(entry)),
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
                        (translated ?? entry).heading,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.type.titleSmall,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        label,
                        style: context.type.bodySmall?.copyWith(
                          color: entry.complete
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
            Text(book.checking ? '正在检查更新' : '暂无官方公告'),
          for (final entry in book.journal.official.take(3))
            UpdateTile(entry, translated: book.journal.translation(entry)),
          if (book.officialError != null)
            Text('暂时无法同步，显示已保存的公告。', style: context.type.bodySmall),
        ],
      ),
    );
  }
}
