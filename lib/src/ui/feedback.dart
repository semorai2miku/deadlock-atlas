import 'package:luma/src/l10n/strings.dart';
import 'package:luma/src/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

/// 瞬时提示替换上一个提示，防止连续操作堆积。
void showLumaNotice(
  BuildContext context,
  String text, {
  IconData icon = Icons.check_circle_outline_rounded,
}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..removeCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        width: MediaQuery.sizeOf(context).width > 560 ? 420 : null,
        duration: const Duration(seconds: 3),
        content: Row(
          children: [
            Icon(icon, size: 20, color: context.colors.onInverseSurface),
            const SizedBox(width: 12),
            Expanded(child: Text(text)),
          ],
        ),
        showCloseIcon: true,
      ),
    );
}

/// 取消、点击遮罩、系统返回和 ESC 都不会被当成确认。
Future<bool> confirmLumaAction(
  BuildContext context, {
  required String title,
  required String message,
  String? confirm,
  String? cancel,
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: Text(cancel ?? context.l10n.cancel),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: context.colors.error,
                  foregroundColor: context.colors.onError,
                )
              : null,
          onPressed: () => Navigator.pop(dialog, true),
          child: Text(confirm ?? context.l10n.confirm),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// 共用一份内容与返回值。窄屏提供可拖动面板，宽屏保留居中的焦点区域。
Future<T?> showLumaSheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) {
  Widget content(BuildContext overlay, ScrollController? controller) {
    return SingleChildScrollView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(title, style: overlay.type.titleLarge),
                ),
              ),
              IconButton(
                tooltip: MaterialLocalizations.of(overlay).closeButtonTooltip,
                onPressed: () => Navigator.pop(overlay),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 16),
          builder(overlay),
        ],
      ),
    );
  }

  if (MediaQuery.sizeOf(context).width >= 680) {
    return showDialog<T>(
      context: context,
      builder: (overlay) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 464,
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: content(overlay, null),
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (overlay) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(overlay).bottom),
      child: SafeArea(
        top: false,
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: .55,
          minChildSize: .35,
          maxChildSize: .94,
          snap: true,
          snapSizes: const [.55],
          builder: content,
        ),
      ),
    ),
  );
}
