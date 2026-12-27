import 'dart:math';

/// Percentages are expressed as 0–100 in the reader. Round only for display.
abstract final class WikiExamples {
  static double combined(double first, double second) =>
      100 - (100 - first) * (100 - second) / 100;

  static ({double reduction, double absorbed, double lost}) hit({
    required double incoming,
    required double first,
    required double second,
    required double barrier,
  }) {
    final reduction = combined(first, second);
    final after = incoming * (1 - reduction / 100);
    final absorbed = min(barrier, after);
    return (reduction: reduction, absorbed: absorbed, lost: after - absorbed);
  }

  /// Purchases draw from the secured balance first.
  static ({int safe, int atRisk}) purchase(
    int total,
    int unsecured,
    int price,
  ) {
    final left = max(0, total - price);
    final atRisk = min(left, unsecured);
    return (safe: left - atRisk, atRisk: atRisk);
  }

  static const pointCosts = [1, 2, 5];
  static int cost(int level) => pointCosts.take(level).fold(0, (a, b) => a + b);
}
