import 'dart:math';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/wiki_examples.dart';
import 'package:luma/src/desk/lesson/elements.dart';
import 'package:luma/src/desk/step_slider.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// Initial examples use the same numbers as the adjacent WIKI paragraphs.
class Calculation extends StatefulWidget {
  const Calculation(this.id, {super.key});
  final String id;
  @override
  State<Calculation> createState() => _CalculationState();
}

class _CalculationState extends State<Calculation> {
  late final List<ValueNotifier<double>> _values = [
    for (final value in _defaults()) ValueNotifier(value),
  ];
  late final Listenable _results = Listenable.merge(_values);

  List<double> _defaults() => switch (widget.id) {
    'resists' => [100, 20, 25, 0],
    'healing' => [100, 20, 10],
    'control' => [5, 20],
    'souls' => [1000, 100, 800],
    'ranked' => [12, 5],
    _ => [80, .6, 50],
  };

  @override
  void dispose() {
    for (final input in _values) {
      input.dispose();
    }
    super.dispose();
  }

  void _reset() {
    final values = _defaults();
    for (final (i, item) in _values.indexed) {
      item.value = values[i];
    }
  }

  void _set(int i, double next) {
    _values[i].value = next;
    if (i == 0 && widget.id == 'souls') {
      for (final other in _values.skip(1)) {
        other.value = other.value.clamp(0, next);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    Widget input(
      int i,
      String label,
      double limit, {
      double min = 0,
      double step = 1,
      String unit = '',
    }) {
      final bounded = widget.id == 'souls' && i != 0;
      final changes = bounded
          ? Listenable.merge([_values.first, _values[i]])
          : _values[i];
      String format(double n) => '${shortNumber(n)}$unit';
      return ListenableBuilder(
        listenable: changes,
        builder: (context, _) {
          final value = _values[i].value;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text(label, style: context.type.labelLarge)),
                  const SizedBox(width: 6),
                  Text(
                    format(value),
                    style: context.type.titleSmall?.copyWith(
                      color: context.colors.primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              StepSlider(
                control: ValueKey('example-$i'),
                min: min,
                max: bounded ? _values.first.value : limit,
                step: step,
                value: value,
                format: format,
                onChanged: (next) => _set(i, next),
              ),
            ],
          );
        },
      );
    }

    final inputs = switch (widget.id) {
      'resists' => [
        input(0, t.wikiReceived, 1000, min: 50, step: 10),
        input(1, t.wikiResistA, 80, unit: '%'),
        input(2, t.wikiResistB, 80, unit: '%'),
        input(3, t.wikiBarrier, 500, step: 5),
      ],
      'healing' => [
        input(0, t.wikiDamageOut, 1000, min: 20, step: 10),
        input(1, t.wikiSustainA, 60, unit: '%'),
        input(2, t.wikiSustainB, 60, unit: '%'),
      ],
      'control' => [
        input(
          0,
          t.wikiDuration,
          10,
          min: .5,
          step: .5,
          unit: context.isEnglish ? ' s' : '秒',
        ),
        input(1, t.wikiDebuffResist, 80, unit: '%'),
      ],
      'souls' => [
        input(0, t.wikiBalance, 8000, min: 100, step: 100),
        input(1, t.wikiUnsecured, 8000, step: 50),
        input(2, t.wikiSpend, 8000, step: 50),
      ],
      'ranked' => [input(0, t.wikiWins, 15), input(1, t.wikiLosses, 30)],
      _ => [
        input(0, t.wikiBaseDamage, 500, min: 10, step: 5),
        input(1, t.wikiMultiplier, 3, step: .05, unit: '×'),
        input(2, t.wikiSpiritPower, 200, step: 5),
      ],
    };

    return ExamplePanel(
      title: t.wikiSimulation,
      trailing: IconButton(
        visualDensity: VisualDensity.compact,
        key: const Key('example-reset'),
        onPressed: _reset,
        tooltip: t.reset,
        icon: const Icon(Icons.restart_alt_rounded, size: 19),
      ),
      children: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(trackHeight: 4),
          child: Column(children: inputs),
        ),
        ListenableBuilder(
          listenable: _results,
          builder: (context, _) => _output(context),
        ),
      ],
    );
  }

  Widget _output(BuildContext context) {
    final t = context.l10n;
    final v = [for (final input in _values) input.value];
    Widget result(String name, String value, double fraction) => Column(
      children: [
        ExampleResult(
          name,
          value,
          featured: true,
          key: const Key('example-result'),
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: fraction.clamp(0, 1),
          minHeight: 6,
          borderRadius: BorderRadius.circular(6),
        ),
      ],
    );
    final widgets = <Widget>[];
    String decimal(num n) => shortNumber(n);
    switch (widget.id) {
      case 'resists':
        final hit = WikiExamples.hit(
          incoming: v[0],
          first: v[1],
          second: v[2],
          barrier: v[3],
        );
        widgets.addAll([
          ExampleResult(t.wikiCombined, '${decimal(hit.reduction)}%'),
          ExampleResult(t.wikiShieldAbsorbed, decimal(hit.absorbed)),
          result(t.wikiLoss, decimal(hit.lost), hit.lost / v[0]),
        ]);
      case 'healing':
        final rate = WikiExamples.combined(v[1], v[2]);
        widgets.addAll([
          ExampleResult(t.wikiSustain, '${decimal(rate)}%'),
          result(t.healing, decimal(v[0] * rate / 100), rate / 100),
        ]);
      case 'control':
        final duration = v[0] * (1 - v[1] / 100);
        widgets.addAll([
          result(
            t.wikiFinalDuration,
            t.timeSeconds(decimal(duration)),
            duration / v[0],
          ),
        ]);
      case 'souls':
        final balance = WikiExamples.purchase(
          v[0].round(),
          v[1].round(),
          v[2].round(),
        );
        final total = balance.safe + balance.atRisk;
        widgets.addAll([
          ExampleResult(t.wikiSecured, '${balance.safe}'),
          ExampleResult(t.wikiUnsecured, '${balance.atRisk}'),
          result(t.wikiAfterBuy, '$total', total / v[0]),
        ]);
      case 'ranked':
        final points = (v[0] * 2 + v[1]).round();
        widgets.addAll([
          ExampleResult(t.wikiQualification, '${min(points, 30)} / 30'),
          result(
            t.wikiPointRule,
            points >= 30 ? t.wikiEligible : t.wikiAmountNeeded(30 - points),
            points / 30,
          ),
        ]);
      default:
        final amount = v[0] + v[1] * v[2];
        widgets.addAll([
          result(
            '${decimal(v[0])} + ${decimal(v[1])} × ${decimal(v[2])}',
            decimal(amount),
            v[0] / amount,
          ),
        ]);
    }
    return Column(children: widgets);
  }
}
