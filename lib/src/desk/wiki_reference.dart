import 'package:flutter/services.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// 只在用户点击时打开浏览器。条目链接精确到本次中文整理所用的修订。
class WikiSourceButton extends StatelessWidget {
  const WikiSourceButton(this.article, {super.key});
  final WikiPage article;

  Future<void> _open(BuildContext context, Uri uri) async {
    final launch = AtlasScope.read(context).openArticle;
    try {
      if (launch != null && await launch(uri)) return;
    } on Exception {
      // 没有关联浏览器时允许复制地址。
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(context.l10n.browserError),
        content: SelectableText('$uri'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.l10n.close),
          ),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: '$uri'));
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(context.l10n.copyLink),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: context.l10n.wikiCredits,
    icon: const Icon(Icons.info_outline_rounded, size: 21),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(context.l10n.wikiCredits),
        content: SizedBox(
          width: 360,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.l10n.wikiAttribution),
              const SizedBox(height: 12),
              for (final (text, uri) in [
                (context.l10n.readSource, article.original),
                ('CC BY-NC-SA 4.0', WikiPage.license),
              ])
                TextButton.icon(
                  onPressed: () => _open(ctx, uri),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: Text(text),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.l10n.close),
          ),
        ],
      ),
    ),
  );
}
