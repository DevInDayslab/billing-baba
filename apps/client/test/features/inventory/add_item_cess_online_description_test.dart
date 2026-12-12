import 'package:billing_baba/features/inventory/application/add_item_form_provider.dart';
import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_form_codec.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cess and online description survive save and reopen', () {
    final saved = <String, String>{};
    ItemPricingFormCodec.applyFormState(
      saved,
      const AddItemFormState(
        additionalCess: 2.5,
        onlineStoreDescription: 'Fresh stock',
      ),
    );

    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.listen(addItemFormProvider, (_, _) {});
    container
        .read(addItemFormProvider.notifier)
        .applyPricingFormSnapshot(ItemPricingFormCodec.readFrom(saved));

    final reopened = container.read(addItemFormProvider);
    expect(reopened.additionalCess, 2.5);
    expect(reopened.onlineStoreDescription, 'Fresh stock');
  });

  test('clearing both removes the stored values', () {
    final saved = <String, String>{
      ItemPricingFormCodec.additionalCessKey: '2.5',
      ItemPricingFormCodec.onlineStoreDescriptionKey: 'Old',
    };

    ItemPricingFormCodec.applyFormState(saved, const AddItemFormState());

    expect(saved, isNot(contains(ItemPricingFormCodec.additionalCessKey)));
    expect(
      saved,
      isNot(contains(ItemPricingFormCodec.onlineStoreDescriptionKey)),
    );
  });
}
