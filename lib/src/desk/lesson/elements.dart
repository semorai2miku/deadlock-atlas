import 'package:luma/luma_ui.dart';
import 'package:material_ui/material_ui.dart';

String shortNumber(num value) =>
    value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

class ExamplePanel extends StatelessWidget {
  const ExamplePanel({
    required this.children,
    this.title,
    this.trailing,
    super.key,
  });
  final String? title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          c.primary.withValues(alpha: .047),
          c.surfaceContainerLow,
        ),
        border: Border.all(color: c.outlineVariant.withValues(alpha: .55)),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title!,
                      style: context.type.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 12),
            ],
            ...children,
          ],
        ),
      ),
    );
  }
}

class ExampleResult extends StatelessWidget {
  const ExampleResult(
    this.label,
    this.value, {
    this.featured = false,
    super.key,
  });
  final String label;
  final String value;
  final bool featured;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          flex: 3,
          child: Text(
            label,
            style: context.type.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          flex: 2,
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style:
                  (featured ? context.type.titleLarge : context.type.titleSmall)
                      ?.copyWith(
                        color: featured
                            ? context.colors.primary
                            : context.colors.onSurface,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
            ),
          ),
        ),
      ],
    ),
  );
}
