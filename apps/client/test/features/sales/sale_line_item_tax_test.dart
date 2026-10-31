import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/utils/sale_line_item_tax.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const taxOnMrp = SaleLineTaxOptions(calculateTaxBasedOnMrp: true);

  group('saleLineTax with calculateTaxBasedOnMrp', () {
    test('uses inclusive GST extraction on MRP, not discounted sale price', () {
      const line = SaleLineItem(
        id: '1',
        qty: 1,
        pricePerUnit: 70,
        discountPercent: 0,
        taxPercent: 18,
        mrp: 100,
      );

      expect(saleLineTax(line), closeTo(12.6, 0.01));
      expect(saleLineTax(line, options: taxOnMrp), closeTo(15.2542, 0.01));
    });

    test('line amount adds MRP tax to exclusive sale subtotal', () {
      const line = SaleLineItem(
        id: '1',
        qty: 2,
        pricePerUnit: 70,
        taxPercent: 18,
        mrp: 100,
      );

      final amount = saleLineAmount(line, options: taxOnMrp);
      expect(amount, closeTo(2 * 70 + 2 * 100 * 18 / 118, 0.01));
    });
  });
}
