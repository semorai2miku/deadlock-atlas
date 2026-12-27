import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/l10n/strings.dart';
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

class WikiExerciseCard extends StatefulWidget {
  const WikiExerciseCard(this.exercise, {super.key});
  final WikiExercise exercise;
  @override
  State<WikiExerciseCard> createState() => _WikiExerciseCardState();
}

class _WikiExerciseCardState extends State<WikiExerciseCard> {
  int? _choice;
  @override
  Widget build(BuildContext context) {
    final prompt = widget.exercise;
    final colors = context.colors;
    final type = context.type;
    Widget button(int index) {
      final correct = index == prompt.answer;
      final active = _choice != null && (correct || _choice == index);
      final accent = correct ? colors.primary : colors.error;
      return Semantics(
        button: true,
        selected: index == _choice,
        child: Material(
          color: active
              ? accent.withValues(alpha: .12)
              : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(13),
          child: InkWell(
            key: ValueKey('exercise-$index'),
            onTap: () => setState(() => _choice = index),
            borderRadius: BorderRadius.circular(13),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (active)
                    Icon(
                      correct
                          ? Icons.check_circle_outline
                          : Icons.highlight_off_rounded,
                      color: accent,
                      size: 18,
                    )
                  else
                    Text(
                      index == 0 ? 'A' : 'B',
                      style: type.labelLarge?.copyWith(color: colors.primary),
                    ),
                  const SizedBox(width: 9),
                  Flexible(
                    child: Text(
                      prompt.choices[index],
                      style: type.bodyMedium?.copyWith(
                        color: active ? accent : colors.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.chat_bubble_outline_rounded,
              size: 19,
              color: colors.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                prompt.question,
                style: type.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  height: 1.55,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 9, runSpacing: 9, children: [button(0), button(1)]),
        if (_choice != null) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(
              prompt.reason,
              key: const Key('exercise-reason'),
              style: type.bodyMedium?.copyWith(
                height: 1.6,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          TextButton.icon(
            onPressed: () => setState(() => _choice = null),
            icon: const Icon(Icons.replay, size: 17),
            label: Text(context.l10n.wikiTryAgain),
          ),
        ],
      ],
    );
  }
}
