import 'dart:async';

import 'package:flutter/services.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/update_text.dart';
import 'package:luma/src/atlas/updates.dart';
import 'package:luma/src/desk/journal_controller.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

extension UpdateSourceLabel on UpdateSource {
  String get label => switch (this) {
    UpdateSource.bilibili => 'B 站中文专栏',
    UpdateSource.steam => 'Steam 公告',
    UpdateSource.forum => '官方论坛',
  };
}

class UpdateReader extends StatefulWidget {
  const UpdateReader(this.entry, {super.key});
  final GameUpdate entry;
  @override
  State<UpdateReader> createState() => _UpdateReaderState();
}

class _UpdateReaderState extends State<UpdateReader> {
  bool? _preferChinese;
  String? _previous;
  List<NoteLine> _lines = [];

  Future<void> _open(BuildContext context, GameUpdate entry) async {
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
    final book = AtlasScope.read(context).updates;
    return ListenableBuilder(
      listenable: book,
      builder: (context, _) {
        final current = book.journal[widget.entry.link] ?? widget.entry;
        final translation = book.journal.translation(current);
        final entry =
            translation != null && (_preferChinese ?? translation.complete)
            ? translation
            : current;
        if (entry.content != _previous) {
          _previous = entry.content;
          _lines = NoteLine.parse(entry.content);
        }
        final padding = context.luma.padding;
        final heroes = {
          for (final hero in AtlasScope.of(context).heroes.values)
            hero.name: hero.id,
        };
        return SelectionArea(
          child: ListView.builder(
            key: ValueKey((entry.link, entry.complete)),
            padding: EdgeInsets.fromLTRB(
              padding,
              padding,
              padding + 5,
              padding + 10,
            ),
            itemCount: _lines.length + 2,
            itemBuilder: (context, i) {
              if (i == 0) {
                return _header(context, current, entry, translation, book);
              }
              if (i > _lines.length) {
                return Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: Text(
                    '图像、视频及完整上下文请查看原文。',
                    style: context.type.bodySmall,
                  ),
                );
              }
              final line = _lines[i - 1];
              return _Paragraph(line, hero: heroes[line.label ?? line.text]);
            },
          ),
        );
      },
    );
  }

  Widget _header(
    BuildContext context,
    GameUpdate current,
    GameUpdate entry,
    GameUpdate? translation,
    JournalController book,
  ) {
    final origin = current.published.toLocal();
    final problem = book.problem(entry);
    final busy = book.downloading(entry);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(entry.heading, style: context.type.headlineSmall),
        if (translation != null && entry.chinese) ...[
          const SizedBox(height: 5),
          Text(
            current.heading,
            style: context.type.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 9),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${dateText(origin, withYear: true)}  ${two(origin.hour)}:${two(origin.minute)}',
              style: context.type.bodySmall,
            ),
            Text(
              entry.source.label,
              style: context.type.labelMedium?.copyWith(
                color: context.colors.primary,
              ),
            ),
            if (entry.complete && !book.storageError)
              Text('已保存在本机', style: context.type.bodySmall),
          ],
        ),
        const SizedBox(height: 7),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (translation != null)
              TextButton.icon(
                onPressed: () =>
                    setState(() => _preferChinese = !entry.chinese),
                icon: const Icon(Icons.translate_rounded, size: 17),
                label: Text(
                  entry.chinese
                      ? '对照英文'
                      : translation.complete
                      ? '阅读中文'
                      : '查看中文摘要',
                ),
              ),
            TextButton.icon(
              onPressed: () => _open(context, entry),
              icon: const Icon(Icons.open_in_new_rounded, size: 17),
              label: const Text('查看原文'),
            ),
          ],
        ),
        const Divider(height: 20),
        if (!entry.complete)
          Wrap(
            spacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                busy
                    ? '正在保存正文'
                    : problem == null
                    ? '专栏摘要'
                    : '${messageFor(problem)}，显示摘要。',
                style: context.type.bodySmall,
              ),
              if (!busy)
                TextButton.icon(
                  onPressed: () => unawaited(book.download(entry)),
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: Text(problem == null ? '保存正文' : '重试'),
                ),
            ],
          ),
        if (_lines.isEmpty) const Text('这条公告主要包含图片或视频。'),
      ],
    );
  }
}

class _Paragraph extends StatelessWidget {
  const _Paragraph(this.line, {this.hero});
  final NoteLine line;
  final int? hero;
  static final _numbers = RegExp(
    r'[+\-−]?\d+(?:\.\d+)?(?:%|秒|分钟|点|级|层|倍|米|s\b)?',
  );

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    final accent = context.colors.primary;
    if (line.style == NoteStyle.heading) {
      return Padding(
        padding: const EdgeInsets.only(top: 17, bottom: 8),
        child: Row(
          children: [
            if (hero != null)
              HeroIcon(hero!, size: 25)
            else
              Container(
                width: 3,
                height: 17,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            const SizedBox(width: 9),
            Expanded(child: Text(line.text, style: type.titleMedium)),
          ],
        ),
      );
    }
    final spans = <InlineSpan>[];
    if (line.label case final label?) {
      spans.add(
        TextSpan(
          text: '$label  ',
          style: TextStyle(fontWeight: FontWeight.w600, color: accent),
        ),
      );
    }
    final text = line.text;
    var start = 0;
    for (final number in _numbers.allMatches(text)) {
      if (number.start > start) {
        spans.add(TextSpan(text: text.substring(start, number.start)));
      }
      spans.add(
        TextSpan(
          text: number[0],
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: accent,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      );
      start = number.end;
    }
    if (start < text.length) spans.add(TextSpan(text: text.substring(start)));
    final bullet = line.style == NoteStyle.bullet;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hero != null) ...[
            HeroIcon(hero!, size: 25),
            const SizedBox(width: 8),
          ] else if (bullet)
            Padding(
              padding: const EdgeInsets.only(top: 10, right: 10),
              child: Icon(Icons.circle, size: 5, color: context.colors.outline),
            ),
          Expanded(
            child: Text.rich(
              TextSpan(children: spans),
              style: type.bodyLarge?.copyWith(height: 1.75),
            ),
          ),
        ],
      ),
    );
  }
}
