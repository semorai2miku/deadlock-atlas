import 'package:luma/src/l10n/strings.dart';
import 'package:luma/src/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

/// 在页面或面板里展示当前状态，不主动发起请求或安排重试。
class LumaStatus extends StatelessWidget {
  const LumaStatus.loading({this.title, this.message, super.key})
    : onRetry = null,
      _loading = true;

  const LumaStatus.empty({this.title, this.message, super.key})
    : onRetry = null,
      _loading = false;

  const LumaStatus.failure({
    required VoidCallback retry,
    this.title,
    this.message,
    super.key,
  }) : onRetry = retry,
       _loading = false;

  final String? title;
  final String? message;
  final VoidCallback? onRetry;
  final bool _loading;

  @override
  Widget build(BuildContext context) {
    final failed = onRetry != null;
    final color = failed ? context.colors.error : context.colors.primary;
    final icon = _loading
        ? Icons.hourglass_top_rounded
        : failed
        ? Icons.error_outline_rounded
        : Icons.inbox_outlined;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: EdgeInsets.all(context.luma.padding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: SizedBox.square(
                dimension: 38,
                child: _loading && !context.reduceMotion
                    ? const CircularProgressIndicator(strokeWidth: 3)
                    : Icon(icon, color: color, size: 38),
              ),
            ),
            SizedBox(height: context.luma.gap),
            Text(
              title ??
                  (_loading
                      ? context.l10n.loading
                      : failed
                      ? context.l10n.loadFailed
                      : context.l10n.empty),
              textAlign: TextAlign.center,
              style: context.type.titleMedium,
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: context.type.bodySmall,
              ),
            ],
            if (failed) ...[
              SizedBox(height: context.luma.gap),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(context.l10n.retry),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
