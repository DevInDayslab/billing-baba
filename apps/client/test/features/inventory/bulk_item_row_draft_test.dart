import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/bulk_item_row_draft.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_form_codec.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_tax_codec.dart';
import 'package:billing_baba/features/pricing/models/price_tier.dart';
import 'package:flutter_test/flutter_test.dart';

const _item = InventoryItem(
  id: 'i1',
  name: 'Paracetamol',
  type: ItemType.product,
  salePrice: 90,
  mrp: 100,
  brandId: 'b1',
  subcategoryId: 's1',
  shortName: 'PCM',
  baseUnitShortName: 'Pcs',
  salePriceTaxInclusive: true,
  pricingForm: PricingFormSnapshot(salePriceDiscount: 5),
);

Map<String, String>? _customFields(
  BulkItemRowDraft draft,
  Map<String, String> existing,
) => draft
    .buildUpdateRequest(defaultGodownId: 'g1', existingCustomFields: existing)!
    .customFields;

void main() {
  test('an untouched row saves nothing', () {
    final draft = BulkItemRowDraft.fromItem(_item, wholesalePrice: 80);
    expect(draft.hasAnyChanges, isFalse);
    expect(draft.buildUpdateRequest(defaultGodownId: 'g1'), isNull);
  });

  test('new item information fields are sent', () {
    final draft = BulkItemRowDraft.fromItem(_item)
      ..shortName = ''
      ..brandId = null
      ..subcategoryId = 's2'
      ..unit = 'Box'
      ..searchKeywords = 'fever, pain'
      ..description = 'Tablet';

    final json = draft.buildUpdateRequest(defaultGodownId: 'g1')!.toJson();

    expect(json['short_name'], isNull);
    expect(json.containsKey('short_name'), isTrue);
    expect(json['brand_id'], isNull);
    expect(json.containsKey('brand_id'), isTrue);
    expect(json['subcategory_id'], 's2');
    expect(json['base_unit'], 'Box');
    expect(json['search_keywords'], ['fever', 'pain']);
    expect(json['description'], 'Tablet');
    expect(draft.itemInformationChangeCount, 6);
  });

  test('saving one custom field keeps the other stored keys', () {
    final draft = BulkItemRowDraft.fromItem(_item)..customFields[1] = 'Cotton';

    final fields = _customFields(draft, {'0': 'Red', '_bb_other': 'x'})!;

    expect(fields['0'], 'Red');
    expect(fields['1'], 'Cotton');
    expect(fields['_bb_other'], 'x');
  });

  test('cess and online description are saved from bulk update', () {
    final draft = BulkItemRowDraft.fromItem(_item)
      ..additionalCess = '3'
      ..onlineStoreDescription = 'Fresh stock';

    final fields = _customFields(draft, {})!;

    expect(fields[ItemPricingFormCodec.additionalCessKey], '3');
    expect(
      fields[ItemPricingFormCodec.onlineStoreDescriptionKey],
      'Fresh stock',
    );
    expect(draft.pricingChangeCount, 1);
    expect(draft.itemInformationChangeCount, 1);
  });

  test('clearing a discount removes its stored key', () {
    final draft = BulkItemRowDraft.fromItem(_item)..salePriceDiscount = '';

    final fields = _customFields(draft, {
      ItemPricingFormCodec.salePriceDiscountKey: '5',
    })!;

    expect(
      fields.containsKey(ItemPricingFormCodec.salePriceDiscountKey),
      isFalse,
    );
  });

  test('a new sale price refreshes the stored tax-inclusive rate', () {
    final draft = BulkItemRowDraft.fromItem(_item)..salePrice = '95';

    final fields = _customFields(draft, {
      ItemPricingTaxCodec.gstInclusiveSalePriceKey: '90',
    })!;

    expect(fields[ItemPricingTaxCodec.gstInclusiveSalePriceKey], '95');
  });

  test(
    'with MRP discounting on, discount and sale price follow each other',
    () {
      final draft = BulkItemRowDraft.fromItem(_item)
        ..setMrpSaleDiscount('20', derive: true);
      expect(draft.salePrice, '80');

      draft.setSalePrice('75', derive: true);
      expect(draft.mrpSaleDiscount, '25');
    },
  );

  test('a percentage discount above 100 is rejected', () {
    final draft = BulkItemRowDraft.fromItem(_item)..salePriceDiscount = '101';
    expect(draft.validate(), isNotNull);
    draft.salePriceDiscountKind = PriceDiscountKind.amount;
    expect(draft.validate(), isNull);
  });

  test('clearing wholesale price removes only the wholesale tier', () {
    final draft = BulkItemRowDraft.fromItem(_item, wholesalePrice: 80)
      ..wholesalePrice = '';

    expect(draft.wholesalePriceChanged, isTrue);
    expect(draft.validate(), isNull);
    expect(
      draft.tierPricesAfter({PriceTier.retail: 90, PriceTier.wholesale: 80}),
      {PriceTier.retail: 90},
    );
  });

  test('editing only the rack keeps the capacity, and the reverse', () {
    final rackOnly = BulkItemRowDraft.fromItem(_item)
      ..location = 'A1'
      ..markLocationTouched();
    final rack = rackOnly
        .buildUpdateRequest(defaultGodownId: 'g1', existingShelf: '40')!
        .location!;
    expect(rack.rack, 'A1');
    expect(rack.shelf, '40');

    final capacityOnly = BulkItemRowDraft.fromItem(_item)
      ..rackCapacity = '12'
      ..markLocationTouched();
    final capacity = capacityOnly
        .buildUpdateRequest(defaultGodownId: 'g1', existingRack: 'B2')!
        .location!;
    expect(capacity.rack, 'B2');
    expect(capacity.shelf, '12');
    expect(capacityOnly.stockChangeCount, 1);
  });
}
