import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_form_codec.dart';
import 'package:billing_baba/features/pricing/models/price_tier.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('online store price by party tier', () {
    test('same price for everyone when variable tier pricing is off', () {
      const snap = PricingFormSnapshot(
        onlineStorePrice: 100,
        onlineStoreWholesalePrice: 80,
      );
      expect(snap.onlineStorePriceFor(PriceTier.wholesale), 100);
      expect(snap.onlineStorePriceFor(PriceTier.retail), 100);
      expect(snap.onlineStorePriceFor(null), 100);
    });

    test('wholesale parties get the wholesale price when it is on', () {
      const snap = PricingFormSnapshot(
        onlineStorePrice: 100,
        onlineStoreVariableTier: true,
        onlineStoreWholesalePrice: 80,
      );
      expect(snap.onlineStorePriceFor(PriceTier.wholesale), 80);
      expect(snap.onlineStorePriceFor('tier_2'), 80);
      expect(snap.onlineStorePriceFor(PriceTier.retail), 100);
      expect(snap.onlineStorePriceFor(null), 100);
    });

    test('falls back to the base price when no wholesale price is set', () {
      const snap = PricingFormSnapshot(
        onlineStorePrice: 100,
        onlineStoreVariableTier: true,
      );
      expect(snap.onlineStorePriceFor(PriceTier.wholesale), 100);
    });

    test('no price set returns null', () {
      expect(
        const PricingFormSnapshot().onlineStorePriceFor('wholesale'),
        isNull,
      );
    });
  });

  group('codec round trip', () {
    test('saves and reloads price, flag and wholesale price', () {
      final fields = <String, String>{};
      ItemPricingFormCodec.applyFormState(
        fields,
        const AddItemFormState(
          onlineStorePrice: 120.5,
          onlineStoreVariableTier: true,
          onlineStoreWholesalePrice: 99,
        ),
      );
      final snap = ItemPricingFormCodec.readFrom(fields);
      expect(snap.onlineStorePrice, 120.5);
      expect(snap.onlineStoreVariableTier, isTrue);
      expect(snap.onlineStoreWholesalePrice, 99);
    });

    test('unticking drops the wholesale price', () {
      final fields = <String, String>{};
      ItemPricingFormCodec.applyFormState(
        fields,
        const AddItemFormState(
          onlineStorePrice: 120,
          onlineStoreVariableTier: true,
          onlineStoreWholesalePrice: 99,
        ),
      );
      ItemPricingFormCodec.applyFormState(
        fields,
        const AddItemFormState(
          onlineStorePrice: 120,
          onlineStoreWholesalePrice: 99,
        ),
      );
      final snap = ItemPricingFormCodec.readFrom(fields);
      expect(snap.onlineStoreVariableTier, isFalse);
      expect(snap.onlineStoreWholesalePrice, isNull);
      expect(snap.onlineStorePrice, 120);
    });
  });
}
