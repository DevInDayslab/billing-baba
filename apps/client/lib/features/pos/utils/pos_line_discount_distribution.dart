/// Proportional line-discount helpers for POS / sale screen.
abstract final class PosLineDiscountDistribution {
  /// Splits [totalAmount] across [grossWeights] by each weight's share of the
  /// sum. Zero or negative weights get 0. Returns amounts in the same order as
  /// [grossWeights]; sum equals [totalAmount] (paise-safe).
  static List<double> distributeAmountByGrossWeights(
    List<double> grossWeights,
    double totalAmount,
  ) {
    if (grossWeights.isEmpty || totalAmount <= 0) {
      return List<double>.filled(grossWeights.length, 0);
    }

    final totalPaise = (totalAmount * 100).round();
    if (totalPaise <= 0) {
      return List<double>.filled(grossWeights.length, 0);
    }

    final weightPaise = grossWeights
        .map((g) => g > 0 ? (g * 100).round() : 0)
        .toList();
    final weightSum = weightPaise.fold<int>(0, (sum, w) => sum + w);
    if (weightSum <= 0) {
      return List<double>.filled(grossWeights.length, 0);
    }

    final positiveIndices = <int>[];
    for (var i = 0; i < weightPaise.length; i++) {
      if (weightPaise[i] > 0) positiveIndices.add(i);
    }
    if (positiveIndices.isEmpty) {
      return List<double>.filled(grossWeights.length, 0);
    }

    final allocatedPaise = List<int>.filled(grossWeights.length, 0);
    var assigned = 0;
    for (var k = 0; k < positiveIndices.length; k++) {
      final i = positiveIndices[k];
      if (k == positiveIndices.length - 1) {
        allocatedPaise[i] = totalPaise - assigned;
      } else {
        final share = (totalPaise * weightPaise[i] / weightSum).floor();
        allocatedPaise[i] = share;
        assigned += share;
      }
    }

    return allocatedPaise.map((p) => p / 100).toList();
  }

  /// Line discount percent from a currency [discountAmount] on [grossTotal].
  static double grossWeightDiscountPercent({
    required double grossTotal,
    required double discountAmount,
  }) {
    if (grossTotal <= 0 || discountAmount <= 0) return 0;
    final percent = discountAmount / grossTotal * 100;
    if (percent.isNaN || percent.isInfinite) return 0;
    return percent.clamp(0, 100).toDouble();
  }

  /// Sum of positive gross totals for selected lines.
  static double sumPositiveGross(List<double> grossWeights) {
    return grossWeights.fold<double>(
      0,
      (sum, g) => sum + (g > 0 ? g : 0),
    );
  }
}
