import 'package:billing_baba/features/pricing/models/price_tier.dart';
import 'package:billing_baba/shared/utils/text_input_formatters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only Retail and Wholesale are selectable, with hint names', () {
    expect(PriceTier.dropdownOptionsFor(), [
      'Retail (One-time customer)',
      'Wholesale (Shopkeeper)',
    ]);
  });

  test('custom business tier names are ignored', () {
    expect(
      PriceTier.labelFor(
        PriceTier.retail,
        apiTierLabels: {'tier_1': '1 time customer'},
      ),
      'Retail (One-time customer)',
    );
  });

  test('label round-trips to key, plain names and legacy tiers still resolve', () {
    for (final tier in PriceTier.all) {
      expect(PriceTier.keyFromLabel(PriceTier.labelFor(tier)), tier);
    }
    expect(PriceTier.keyFromLabel('Wholesale'), PriceTier.wholesale);
  });

  test('whole prices show without decimals', () {
    expect(formatIndianItemPriceField(100), '100');
    expect(formatIndianItemPriceField(1500), '1,500');
    expect(formatIndianItemPriceField(100.5), '100.5');
    expect(formatIndianItemPriceField(0), '');
  });
}
