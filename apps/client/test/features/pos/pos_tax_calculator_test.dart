import 'package:billing_baba/features/pos/application/pos_tax_calculator.dart';
import 'package:billing_baba/features/pos/models/cart_item.dart';
import 'package:billing_baba/features/pos/models/pos_item.dart';
import 'package:flutter_test/flutter_test.dart';

CartItem _line({
  required double price,
  required double rate,
  bool inclusive = true,
  int qty = 1,
  String id = 'i1',
}) {
  return CartItem(
    item: PosItem(
      id: id,
      name: id,
      sku: id,
      price: price,
      stock: 100,
      taxPercent: rate,
      priceIsTaxInclusive: inclusive,
    ),
    quantity: qty,
  );
}

void main() {
  group('computePosCartTax', () {
    test('tax-inclusive price keeps the total and extracts the tax', () {
      final tax = computePosCartTax(
        items: [_line(price: 118, rate: 18)],
        billDiscountAmount: 0,
        settings: const PosTaxSettings(),
      );
      expect(tax.taxable, closeTo(100, 0.001));
      expect(tax.totalTax, closeTo(18, 0.001));
      expect(tax.cgst, closeTo(9, 0.001));
      expect(tax.sgst, closeTo(9, 0.001));
      expect(tax.igst, 0);
      expect(tax.taxable + tax.totalTax, closeTo(118, 0.001));
    });

    test('tax-exclusive price adds the tax on top', () {
      final tax = computePosCartTax(
        items: [_line(price: 100, rate: 18, inclusive: false)],
        billDiscountAmount: 0,
        settings: const PosTaxSettings(),
      );
      expect(tax.taxable, closeTo(100, 0.001));
      expect(tax.totalTax, closeTo(18, 0.001));
    });

    test('each line uses its own item rate', () {
      final tax = computePosCartTax(
        items: [
          _line(price: 118, rate: 18, id: 'a'),
          _line(price: 105, rate: 5, id: 'b'),
          _line(price: 6, rate: 0, id: 'c'),
        ],
        billDiscountAmount: 0,
        settings: const PosTaxSettings(),
      );
      expect(tax.totalTax, closeTo(18 + 5, 0.001));
      expect(tax.taxable, closeTo(100 + 100 + 6, 0.001));
    });

    test('no tax at all when GST is off', () {
      final tax = computePosCartTax(
        items: [_line(price: 118, rate: 18)],
        billDiscountAmount: 0,
        settings: const PosTaxSettings(gstEnabled: false),
      );
      expect(tax.totalTax, 0);
      expect(tax.taxable, closeTo(118, 0.001));
    });

    test('inter-state supply charges IGST only', () {
      final tax = computePosCartTax(
        items: [_line(price: 118, rate: 18)],
        billDiscountAmount: 0,
        settings: const PosTaxSettings(isInterState: true),
      );
      expect(tax.usesIgst, isTrue);
      expect(tax.igst, closeTo(18, 0.001));
      expect(tax.cgst, 0);
      expect(tax.sgst, 0);
    });

    test('a bill-level rate overrides every line rate', () {
      final tax = computePosCartTax(
        items: [
          _line(price: 112, rate: 18, id: 'a'),
          _line(price: 112, rate: 0, id: 'b'),
        ],
        billDiscountAmount: 0,
        settings: const PosTaxSettings(overridePercent: 12),
      );
      expect(tax.totalTax, closeTo(24, 0.001));
    });

    test('bill discount is shared across lines before tax', () {
      final tax = computePosCartTax(
        items: [
          _line(price: 100, rate: 10, inclusive: false, id: 'a'),
          _line(price: 100, rate: 0, inclusive: false, id: 'b'),
        ],
        billDiscountAmount: 20,
        settings: const PosTaxSettings(),
      );
      // Each line takes ₹10 of the discount: 90 taxable at 10% + 90 at 0%.
      expect(tax.taxable, closeTo(180, 0.001));
      expect(tax.totalTax, closeTo(9, 0.001));
    });
  });
}
