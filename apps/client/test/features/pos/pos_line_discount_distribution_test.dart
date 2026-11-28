import 'package:billing_baba/features/pos/utils/pos_line_discount_distribution.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('distributeAmountByGrossWeights', () {
    test('splits ₹250 across ₹500 and ₹50 by weight', () {
      final shares = PosLineDiscountDistribution.distributeAmountByGrossWeights(
        [500, 50],
        250,
      );
      expect(shares.length, 2);
      expect(shares[0], closeTo(227.27, 0.02));
      expect(shares[1], closeTo(22.73, 0.02));
      expect(shares[0] + shares[1], closeTo(250, 0.001));
    });

    test('splits ₹400 across ₹1000 and ₹5', () {
      final shares = PosLineDiscountDistribution.distributeAmountByGrossWeights(
        [1000, 5],
        400,
      );
      expect(shares[0], closeTo(398.01, 0.02));
      expect(shares[1], closeTo(1.99, 0.02));
      expect(shares[0] + shares[1], closeTo(400, 0.001));
    });

    test('sum of shares equals total exactly in paise', () {
      final weights = <double>[100, 250, 33.33, 7.5];
      const total = 123.45;
      final shares = PosLineDiscountDistribution.distributeAmountByGrossWeights(
        weights,
        total,
      );
      expect(shares.fold<double>(0, (a, b) => a + b), closeTo(total, 0.001));
    });

    test('zero-gross lines get no share', () {
      final shares = PosLineDiscountDistribution.distributeAmountByGrossWeights(
        [0, 100, 0],
        50,
      );
      expect(shares[0], 0);
      expect(shares[2], 0);
      expect(shares[1], 50);
    });

    test('single positive line gets full amount', () {
      final shares = PosLineDiscountDistribution.distributeAmountByGrossWeights(
        [75],
        40,
      );
      expect(shares.single, 40);
    });

    test('empty or zero total returns zeros', () {
      expect(
        PosLineDiscountDistribution.distributeAmountByGrossWeights([], 10),
        isEmpty,
      );
      expect(
        PosLineDiscountDistribution.distributeAmountByGrossWeights(
          [100],
          0,
        ).single,
        0,
      );
    });
  });

  group('grossWeightDiscountPercent', () {
    test('converts amount to percent', () {
      expect(
        PosLineDiscountDistribution.grossWeightDiscountPercent(
          grossTotal: 500,
          discountAmount: 250,
        ),
        50,
      );
    });

    test('clamps to 100', () {
      expect(
        PosLineDiscountDistribution.grossWeightDiscountPercent(
          grossTotal: 10,
          discountAmount: 20,
        ),
        100,
      );
    });

    test('returns 0 for zero gross', () {
      expect(
        PosLineDiscountDistribution.grossWeightDiscountPercent(
          grossTotal: 0,
          discountAmount: 10,
        ),
        0,
      );
    });
  });
}
