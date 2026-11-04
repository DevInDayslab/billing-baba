import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_form_codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ItemPricingFormCodec round-trips pricing tab fields', () {
    const form = AddItemFormState(
      mrp: 1200,
      mrpSaleDiscount: 10,
      mrpWholesaleDiscount: 15,
      salePriceDiscount: 5,
      minWholesaleQty: 12,
      minWholesaleQtyUnitId: 'unit-1',
      wholesalePriceTaxMode: PriceTaxMode.withTax,
    );

    final encoded = <String, String>{};
    ItemPricingFormCodec.applyFormState(encoded, form);
    final snapshot = ItemPricingFormCodec.readFrom(encoded);

    expect(snapshot.mrpSaleDiscount, 10);
    expect(snapshot.mrpWholesaleDiscount, 15);
    expect(snapshot.salePriceDiscount, 5);
    expect(snapshot.minWholesaleQty, 12);
    expect(snapshot.minWholesaleQtyUnitId, 'unit-1');
    expect(snapshot.wholesalePriceTaxMode, PriceTaxMode.withTax);
  });
}
