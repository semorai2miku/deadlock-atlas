import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/desk/external_link.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// 只在用户点击时打开浏览器。条目链接精确到本次中文整理所用的修订。
class WikiSourceButton extends StatelessWidget {
  WikiSourceButton(WikiPage article, {super.key})
    : sources = [article],
      labels = const {};
  const WikiSourceButton.multiple(
    this.sources, {
    this.labels = const {},
    super.key,
  });
  final Map<String, String> labels;
  final List<WikiPage> sources;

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
                for (final source in sources)
                  (
                    sources.length == 1
                        ? context.l10n.readSource
                        : labels[source.title] ?? source.title,
                    source.original,
                  ),
                ('CC BY-NC-SA 4.0', WikiPage.license),
              ])
                TextButton.icon(
                  onPressed: () => openExternalLink(ctx, uri),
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
