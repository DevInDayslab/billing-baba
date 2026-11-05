import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_discount.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ItemPricingDiscount', () {
    test('percentFromMrp rounds to two decimals', () {
      const mrp = 120.0;
      const salePrice = 92.27999999999999;
      expect(
        ItemPricingDiscount.percentFromMrp(mrp: mrp, salePrice: salePrice),
        23.1,
      );
      expect(
        ItemPricingDiscount.formatDiscountForField(
          ItemPricingDiscount.percentFromMrp(mrp: mrp, salePrice: salePrice),
        ),
        '23.1',
      );
    });

    test('saleFromMrp uses rounded percentage discount', () {
      final price = ItemPricingDiscount.saleFromMrp(
        mrp: 120,
        discount: 23.1,
        kind: PriceDiscountKind.percentage,
      );
      expect(price, 92.28);
    });
  });
}
