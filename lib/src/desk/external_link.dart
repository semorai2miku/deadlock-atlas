import 'package:flutter/services.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

Future<void> openExternalLink(BuildContext context, Uri uri) async {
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
            try {
              await Clipboard.setData(ClipboardData(text: '$uri'));
              if (ctx.mounted) Navigator.pop(ctx);
            } on PlatformException {
              if (ctx.mounted) notifyUser(ctx, ctx.l10n.clipboardError);
            }
          },
          child: Text(context.l10n.copyLink),
        ),
      ],
    ),
  );
}
