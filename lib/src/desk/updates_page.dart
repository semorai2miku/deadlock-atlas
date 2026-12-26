import 'package:flutter/services.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/updates.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

extension _SourceLabel on UpdateSource {
  String get label => switch (this) {
    UpdateSource.bilibili => 'B 站中文专栏',
    UpdateSource.steam => 'Steam 公告',
    UpdateSource.forum => '官方论坛',
  };
}

class UpdatesPage extends StatefulWidget {
  const UpdatesPage({super.key});
  @override
  State<UpdatesPage> createState() => _UpdatesPageState();
}

class _UpdatesPageState extends State<UpdatesPage> {
  bool _chinese = true;
  Uri? _selection;
  String _keyword = '';

  @override
  Widget build(BuildContext context) {
    final api = AtlasScope.read(context).api;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PageHead('更新日志'),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: true, label: Text('中文专栏')),
                ButtonSegment(value: false, label: Text('官方日志')),
              ],
              selected: {_chinese},
              onSelectionChanged: (v) => setState(() {
                _chinese = v.single;
                _selection = null;
                _keyword = '';
              }),
            ),
            SizedBox(
              width: 275,
              child: TextField(
                key: ValueKey(_chinese),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: '在日志中搜索',
                  isDense: true,
                ),
                onChanged: (text) => setState(() {
                  _keyword = text.trim().toLowerCase();
                  _selection = null;
                }),
              ),
            ),
          ],
        ),
        Expanded(
          child: QueryView<List<GameUpdate>>(
            query: api.updates(chinese: _chinese),
            builder: (context, data, refresh) {
              final records = data.value
                  .where(
                    (u) =>
                        _keyword.isEmpty ||
                        u.title.toLowerCase().contains(_keyword) ||
                        u.text.toLowerCase().contains(_keyword),
                  )
                  .toList();
              final selected =
                  records.where((r) => r.link == _selection).firstOrNull ??
                  records.firstOrNull;
              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: SyncLine(data)),
                      Text(
                        '${records.length} 条',
                        style: context.type.bodySmall,
                      ),
                      IconButton(
                        tooltip: '刷新日志',
                        onPressed: data.refreshing ? null : refresh,
                        icon: const Icon(Icons.refresh_rounded, size: 20),
                      ),
                    ],
                  ),
                  Expanded(
                    child: selected == null
                        ? const Center(
                            child: LumaStatus.empty(title: '没有找到更新日志'),
                          )
                        : LumaResponsive(
                            select: (width) => width >= 760,
                            builder: (wide) {
                              final list = ListView.builder(
                                key: ValueKey((_chinese, _keyword)),
                                itemCount: records.length,
                                padding: const EdgeInsets.only(bottom: 16),
                                itemBuilder: (context, index) {
                                  final entry = records[index];
                                  return UpdateTile(
                                    entry,
                                    selected:
                                        wide && selected.link == entry.link,
                                    onTap: wide
                                        ? () => setState(
                                            () => _selection = entry.link,
                                          )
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
                                      padding: EdgeInsets.only(
                                        bottom: context.luma.gap,
                                      ),
                                      child: LumaPanel(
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
            },
          ),
        ),
      ],
    );
  }
}

/// 首页和更新目录共用同一套标题、来源、日期和原文入口。
class UpdateTile extends StatelessWidget {
  const UpdateTile(this.entry, {this.selected = false, this.onTap, super.key});
  final GameUpdate entry;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final date = entry.published.toLocal();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: selected ? context.luma.selection : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap:
              onTap ??
              () => pushPage(
                context,
                PageRouteFrame(title: '更新详情', body: UpdateReader(entry)),
              ),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 50,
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
                        entry.title.replaceFirst('【更新日志】', ''),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.type.titleSmall,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        entry.source.label,
                        style: context.type.bodySmall?.copyWith(
                          color: context.colors.primary,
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

class UpdateReader extends StatelessWidget {
  const UpdateReader(this.entry, {super.key});
  final GameUpdate entry;

  Future<void> _open(BuildContext context) async {
    final launch = AtlasScope.read(context).openArticle;
    try {
      if (launch != null && await launch(entry.link)) return;
    } on Exception {
      // 系统没有默认浏览器时仍能取得原文链接。
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('无法打开浏览器'),
        content: SelectableText('${entry.link}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: '${entry.link}'));
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('复制链接'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final api = AtlasScope.read(context).api;
    final id = entry.articleId;
    Widget text(String value) => SelectableText(
      value.isEmpty ? '这条日志包含图片或视频，请在原文查看。' : value,
      style: context.type.bodyLarge?.copyWith(height: 1.85),
    );
    return SelectionArea(
      child: ReadingPage(
        children: [
          Text(
            entry.title,
            style: context.type.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                '${entry.source.label}  ·  ${dateText(entry.published, withYear: true)}',
                style: context.type.bodySmall,
              ),
              TextButton.icon(
                onPressed: () => _open(context),
                icon: const Icon(Icons.open_in_new_rounded, size: 17),
                label: const Text('查看原文'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 18),
          if (id == null)
            text(entry.text)
          else
            QueryView<String>(
              query: api.article(id),
              builder: (context, body, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  text(body.value),
                  if (body.failure != null) SyncLine(body),
                ],
              ),
              fallback: (context, error, retry) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (error == null)
                    const LinearProgressIndicator()
                  else
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${messageFor(error)}。以下为专栏摘要。',
                          style: context.type.bodySmall,
                        ),
                        TextButton(onPressed: retry, child: const Text('重试')),
                      ],
                    ),
                  const SizedBox(height: 14),
                  text(entry.text),
                ],
              ),
            ),
          const SizedBox(height: 24),
          Text('仅显示公开文本，图片、视频和完整排版请查看原文。', style: context.type.bodySmall),
        ],
      ),
    );
  }
}
