import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/mappers/category_mapper.dart';
import 'package:billing_baba/features/inventory/models/requests/item_requests.dart';
import 'package:billing_baba/features/inventory/utils/item_custom_fields_codec.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_discount.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_form_codec.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_tax_codec.dart';
import 'package:billing_baba/features/inventory/utils/rack_location_capacity.dart';
import 'package:billing_baba/features/pricing/models/price_tier.dart';

/// Editable row state for Vyapar-style bulk update grids.
class BulkItemRowDraft {
  BulkItemRowDraft.fromItem(InventoryItem item, {double? wholesalePrice})
    : itemId = item.id,
      name = item.name,
      categoryId = CategoryMapper.toApiCategoryId(item.categoryId),
      subcategoryId = item.subcategoryId,
      brandId = item.brandId,
      unit = item.baseUnitShortName ?? '',
      shortName = item.shortName ?? '',
      searchKeywords = item.searchKeywords.join(', '),
      description = item.description ?? '',
      customFields = _slots(item.customFieldSlots),
      hsnCode = item.hsnCode ?? '',
      itemCode = item.barcode ?? '',
      purchasePrice = _formatNum(item.purchasePrice),
      salePrice = _formatNum(item.salePrice),
      mrp = _formatNum(item.mrp),
      taxRate = item.defaultTaxRate?.toString() ?? '',
      purchaseTaxMode = _taxModeFromInclusive(item.purchasePriceTaxInclusive),
      saleTaxMode = _taxModeFromInclusive(item.salePriceTaxInclusive),
      mrpSaleDiscount = _formatOptional(item.pricingForm.mrpSaleDiscount),
      mrpSaleDiscountKind =
          item.pricingForm.mrpSaleDiscountKind ?? PriceDiscountKind.percentage,
      salePriceDiscount = _formatOptional(item.pricingForm.salePriceDiscount),
      salePriceDiscountKind =
          item.pricingForm.salePriceDiscountKind ??
          PriceDiscountKind.percentage,
      wholesalePrice = _formatOptional(wholesalePrice),
      wholesaleTaxMode =
          item.pricingForm.wholesalePriceTaxMode ?? PriceTaxMode.withTax,
      minWholesaleQty = _formatOptional(item.pricingForm.minWholesaleQty),
      onlineStorePrice = _formatOptional(item.pricingForm.onlineStorePrice),
      additionalCess = _formatOptional(item.pricingForm.additionalCess),
      onlineStoreDescription = item.pricingForm.onlineStoreDescription ?? '',
      openingQuantity = '',
      atPrice = '',
      asOfDate = DateTime.now(),
      currentQuantity = _formatNum(item.quantity),
      minStock = _formatNum(item.reorderLevel),
      location = '',
      rackCapacity = '',
      _hasStoredWholesaleDiscount =
          (item.pricingForm.mrpWholesaleDiscount ?? 0) > 0,
      _wholesaleDiscountKind =
          item.pricingForm.mrpWholesaleDiscountKind ??
          PriceDiscountKind.percentage {
    _original = _snapshot();
  }

  final String itemId;

  String name;

  /// `null` means uncategorized (same as the API / local row).
  String? categoryId;
  String? subcategoryId;
  String? brandId;

  /// Base unit short name.
  String unit;
  String shortName;

  /// Comma-separated.
  String searchKeywords;
  String description;

  /// One value per custom field slot.
  final List<String> customFields;
  String hsnCode;
  String itemCode;
  String purchasePrice;
  String salePrice;
  String mrp;
  String taxRate;
  PriceTaxMode purchaseTaxMode;
  PriceTaxMode saleTaxMode;

  /// Discount on MRP that gives the sale price.
  String mrpSaleDiscount;
  PriceDiscountKind mrpSaleDiscountKind;

  /// Discount given on the sale price at billing time.
  String salePriceDiscount;
  PriceDiscountKind salePriceDiscountKind;
  String wholesalePrice;
  PriceTaxMode wholesaleTaxMode;
  String minWholesaleQty;
  String onlineStorePrice;
  String onlineStoreDescription;
  String additionalCess;

  String openingQuantity;
  String atPrice;
  DateTime? asOfDate;
  final String currentQuantity;
  String minStock;

  /// Input only: the saved rack and capacity are not shown.
  String location;
  String rackCapacity;

  final bool _hasStoredWholesaleDiscount;
  final PriceDiscountKind _wholesaleDiscountKind;
  late final Map<String, Object?> _original;

  bool _openingTouched = false;
  bool _locationTouched = false;

  void markOpeningTouched() => _openingTouched = true;
  void markLocationTouched() => _locationTouched = true;

  /// Edits below mirror Add Item when [derive] (sale price from MRP discount)
  /// is switched on.
  void setMrpSaleDiscount(String value, {required bool derive}) {
    mrpSaleDiscount = value;
    if (derive) _salePriceFromDiscount();
  }

  void setMrpSaleDiscountKind(PriceDiscountKind kind, {required bool derive}) {
    mrpSaleDiscountKind = kind;
    if (derive) _salePriceFromDiscount();
  }

  void setMrp(String value, {required bool derive}) {
    mrp = value;
    if (derive && _number(mrpSaleDiscount) > 0) _salePriceFromDiscount();
  }

  void setSalePrice(String value, {required bool derive}) {
    salePrice = value;
    if (!derive || _number(mrp) <= 0) return;
    mrpSaleDiscount = _formatOptional(
      ItemPricingDiscount.discountFromMrp(
        mrp: _number(mrp),
        price: _number(value),
        kind: mrpSaleDiscountKind,
      ),
    );
  }

  void _salePriceFromDiscount() {
    if (_number(mrp) <= 0) return;
    salePrice = _formatNum(
      ItemPricingDiscount.saleFromMrp(
        mrp: _number(mrp),
        discount: _number(mrpSaleDiscount),
        kind: mrpSaleDiscountKind,
      ),
    );
  }

  Map<String, Object?> _snapshot() => {
    'name': name.trim(),
    'categoryId': categoryId,
    'subcategoryId': subcategoryId,
    'brandId': brandId,
    'unit': unit,
    'shortName': shortName.trim(),
    'searchKeywords': _keywords().join(','),
    'description': description.trim(),
    'hsnCode': hsnCode.trim(),
    'itemCode': itemCode.trim(),
    'purchasePrice': purchasePrice.trim(),
    'salePrice': salePrice.trim(),
    'mrp': mrp.trim(),
    'taxRate': taxRate.trim(),
    'purchaseTaxMode': purchaseTaxMode,
    'saleTaxMode': saleTaxMode,
    'mrpSaleDiscount': mrpSaleDiscount.trim(),
    'mrpSaleDiscountKind': mrpSaleDiscountKind,
    'salePriceDiscount': salePriceDiscount.trim(),
    'salePriceDiscountKind': salePriceDiscountKind,
    'wholesalePrice': wholesalePrice.trim(),
    'wholesaleTaxMode': wholesaleTaxMode,
    'minWholesaleQty': minWholesaleQty.trim(),
    'onlineStorePrice': onlineStorePrice.trim(),
    'onlineStoreDescription': onlineStoreDescription.trim(),
    'additionalCess': additionalCess.trim(),
    'minStock': minStock.trim(),
    for (var i = 0; i < customFields.length; i++)
      'custom$i': customFields[i].trim(),
  };

  int _changes(Iterable<String> keys) {
    final current = _snapshot();
    return keys.where((key) => current[key] != _original[key]).length;
  }

  bool _changed(String key) => _changes([key]) > 0;

  static const _pricingKeys = [
    'purchasePrice',
    'salePrice',
    'mrp',
    'taxRate',
    'purchaseTaxMode',
    'saleTaxMode',
    'mrpSaleDiscount',
    'mrpSaleDiscountKind',
    'salePriceDiscount',
    'salePriceDiscountKind',
    'wholesalePrice',
    'wholesaleTaxMode',
    'minWholesaleQty',
    'onlineStorePrice',
    'additionalCess',
  ];

  /// Price and tax columns only (name / category / HSN count as item info).
  int get pricingChangeCount => _changes(_pricingKeys);

  int get stockChangeCount {
    var count = _changes(const ['minStock']);
    if (_openingTouched &&
        (openingQuantity.trim().isNotEmpty || atPrice.trim().isNotEmpty)) {
      count++;
    }
    if (_writesRack) count++;
    if (_writesCapacity) count++;
    return count;
  }

  int get itemInformationChangeCount => _changes([
    'name',
    'categoryId',
    'subcategoryId',
    'brandId',
    'unit',
    'shortName',
    'searchKeywords',
    'description',
    'hsnCode',
    'itemCode',
    'onlineStoreDescription',
    for (var i = 0; i < customFields.length; i++) 'custom$i',
  ]);

  bool get hasAnyChanges =>
      pricingChangeCount > 0 ||
      stockChangeCount > 0 ||
      itemInformationChangeCount > 0;

  bool get _writesRack => _locationTouched && location.trim().isNotEmpty;
  bool get _writesCapacity =>
      _locationTouched && rackCapacity.trim().isNotEmpty;

  /// The server replaces rack and capacity together, so the one that was not
  /// typed has to be read first.
  bool get needsExistingLocation => _writesRack || _writesCapacity;

  /// True when saving needs a godown (opening stock or rack location).
  bool get needsGodown =>
      (_openingTouched && openingQuantity.trim().isNotEmpty) ||
      needsExistingLocation;

  bool get wholesalePriceChanged => _changed('wholesalePrice');

  /// The item's tier prices with only the wholesale entry replaced.
  Map<String, double> tierPricesAfter(Map<String, double> existing) {
    final tiers = Map<String, double>.from(existing);
    final price = _number(wholesalePrice);
    if (price > 0) {
      tiers[PriceTier.wholesale] = price;
    } else {
      tiers.remove(PriceTier.wholesale);
    }
    return tiers;
  }

  /// True when saving rewrites `custom_fields`, which the server replaces as a
  /// whole, so the stored map has to be read first.
  bool get needsItemDetail =>
      _changes([
            'salePrice',
            'purchaseTaxMode',
            'saleTaxMode',
            'mrpSaleDiscount',
            'mrpSaleDiscountKind',
            'salePriceDiscount',
            'salePriceDiscountKind',
            'wholesaleTaxMode',
            'minWholesaleQty',
            'onlineStorePrice',
            'onlineStoreDescription',
            'additionalCess',
            for (var i = 0; i < customFields.length; i++) 'custom$i',
          ]) >
          0 ||
      (_hasStoredWholesaleDiscount &&
          (_changed('mrp') || wholesalePriceChanged));

  /// First problem that would make this row's save wrong, or `null`.
  String? validate() {
    if (name.trim().isEmpty) return 'Item name cannot be empty.';
    if (_changed('unit') && unit.trim().isEmpty) return 'Select a unit.';

    String? number(String label, String value, {String? key}) {
      final text = value.trim();
      if (text.isEmpty) {
        // Prices the server cannot unset must not be silently ignored.
        final original = key == null ? '' : '${_original[key] ?? ''}';
        return original.isEmpty
            ? null
            : '$label cannot be cleared. Enter a value.';
      }
      final parsed = double.tryParse(text);
      if (parsed == null || parsed < 0) return '$label must be a valid number.';
      return null;
    }

    String? discount(String label, String value, PriceDiscountKind kind) =>
        number(label, value) ??
        (ItemPricingDiscount.percentageOverMaxError(
                  kind: kind,
                  value: _number(value),
                ) ==
                null
            ? null
            : '$label cannot be more than 100%.');

    final capacity = rackCapacity.trim();
    if (capacity.isNotEmpty && (int.tryParse(capacity) ?? -1) <= 0) {
      return 'Rack capacity must be a whole number.';
    }

    return number('Purchase price', purchasePrice, key: 'purchasePrice') ??
        number('Sale price', salePrice, key: 'salePrice') ??
        number('MRP', mrp, key: 'mrp') ??
        number('Min stock', minStock, key: 'minStock') ??
        number('Opening qty', openingQuantity) ??
        number('At price', atPrice) ??
        number('Wholesale price', wholesalePrice) ??
        number('Min wholesale qty', minWholesaleQty) ??
        number('Online store price', onlineStorePrice) ??
        number('Additional cess', additionalCess) ??
        discount('Discount on MRP', mrpSaleDiscount, mrpSaleDiscountKind) ??
        discount(
          'Discount on sale price',
          salePriceDiscount,
          salePriceDiscountKind,
        );
  }

  UpdateItemRequest? buildUpdateRequest({
    required String? defaultGodownId,
    Map<String, String>? existingCustomFields,
    String? existingRack,
    String? existingShelf,
  }) {
    if (!hasAnyChanges) return null;

    String? ifChanged(String key, String value) =>
        _changed(key) ? value.trim() : null;
    String? price(String key, String value) =>
        _changed(key) && value.trim().isNotEmpty ? value.trim() : null;

    final categoryChanged = _changed('categoryId');
    final keywords = _keywords();

    CreateItemLocationRequest? locationRequest;
    if (needsExistingLocation && defaultGodownId != null) {
      locationRequest = CreateItemLocationRequest(
        godownId: defaultGodownId,
        rack: _writesRack ? location.trim() : existingRack,
        shelf: _writesCapacity
            ? RackLocationCapacity.toShelf(int.parse(rackCapacity.trim()))
            : existingShelf,
      );
    }

    return UpdateItemRequest(
      name: ifChanged('name', name),
      hsnCode: ifChanged('hsnCode', hsnCode),
      barcode: ifChanged('itemCode', itemCode),
      description: ifChanged('description', description),
      categoryId: categoryChanged ? categoryId : null,
      clearCategory: categoryChanged && categoryId == null,
      subcategoryId: _changed('subcategoryId') ? subcategoryId : null,
      clearSubcategory: _changed('subcategoryId') && subcategoryId == null,
      brandId: _changed('brandId') ? brandId : null,
      clearBrand: _changed('brandId') && brandId == null,
      baseUnit: _changed('unit') ? unit : null,
      shortName: ifChanged('shortName', shortName),
      clearShortName: _changed('shortName') && shortName.trim().isEmpty,
      searchKeywords: _changed('searchKeywords') ? keywords : null,
      clearSearchKeywords: _changed('searchKeywords') && keywords.isEmpty,
      salePrice: price('salePrice', salePrice),
      purchasePrice: price('purchasePrice', purchasePrice),
      mrp: price('mrp', mrp),
      defaultTaxRate: price('taxRate', taxRate),
      clearDefaultTaxRate: _changed('taxRate') && taxRate.trim().isEmpty,
      reorderLevel: price('minStock', minStock),
      openingQuantity: _openingTouched && openingQuantity.trim().isNotEmpty
          ? openingQuantity.trim()
          : null,
      openingCostPerUnit: _openingTouched && atPrice.trim().isNotEmpty
          ? atPrice.trim()
          : null,
      openingGodownId: _openingTouched && openingQuantity.trim().isNotEmpty
          ? defaultGodownId
          : null,
      location: locationRequest,
      customFields: existingCustomFields == null
          ? null
          : _mergeCustomFields(existingCustomFields),
    );
  }

  Map<String, String>? _mergeCustomFields(Map<String, String> existing) {
    if (!needsItemDetail) return null;
    final fields = Map<String, String>.from(existing);

    void put(String key, String value) {
      if (value.trim().isEmpty) {
        fields.remove(key);
      } else {
        fields[key] = value.trim();
      }
    }

    void positive(String key, String value) =>
        put(key, _number(value) > 0 ? value : '');

    if (_changed('purchaseTaxMode') || _changed('saleTaxMode')) {
      fields[ItemPricingTaxCodec.purchasePriceTaxModeKey] = _taxModeStorage(
        purchaseTaxMode,
      );
      fields[ItemPricingTaxCodec.salePriceTaxModeKey] = _taxModeStorage(
        saleTaxMode,
      );
    }
    if (_changed('salePrice') || _changed('saleTaxMode')) {
      // A stored inclusive rate for the old price would override the new one.
      positive(
        ItemPricingTaxCodec.gstInclusiveSalePriceKey,
        saleTaxMode == PriceTaxMode.withTax ? salePrice : '',
      );
    }
    if (_changed('mrpSaleDiscount') || _changed('mrpSaleDiscountKind')) {
      positive(ItemPricingFormCodec.mrpSaleDiscountKey, mrpSaleDiscount);
      put(
        ItemPricingFormCodec.mrpSaleDiscountKindKey,
        _kindStorage(mrpSaleDiscountKind),
      );
    }
    if (_changed('salePriceDiscount') || _changed('salePriceDiscountKind')) {
      positive(ItemPricingFormCodec.salePriceDiscountKey, salePriceDiscount);
      put(
        ItemPricingFormCodec.salePriceDiscountKindKey,
        _kindStorage(salePriceDiscountKind),
      );
    }
    if (_changed('wholesaleTaxMode')) {
      fields[ItemPricingFormCodec.wholesalePriceTaxModeKey] = _taxModeStorage(
        wholesaleTaxMode,
      );
    }
    if (_hasStoredWholesaleDiscount &&
        (_changed('mrp') || wholesalePriceChanged)) {
      positive(
        ItemPricingFormCodec.mrpWholesaleDiscountKey,
        _formatNum(
          ItemPricingDiscount.discountFromMrp(
            mrp: _number(mrp),
            price: _number(wholesalePrice),
            kind: _wholesaleDiscountKind,
          ),
        ),
      );
    }
    if (_changed('minWholesaleQty')) {
      positive(ItemPricingFormCodec.minWholesaleQtyKey, minWholesaleQty);
    }
    if (_changed('onlineStorePrice')) {
      positive(ItemPricingFormCodec.onlineStorePriceKey, onlineStorePrice);
    }
    if (_changed('onlineStoreDescription')) {
      put(
        ItemPricingFormCodec.onlineStoreDescriptionKey,
        onlineStoreDescription,
      );
    }
    if (_changed('additionalCess')) {
      positive(ItemPricingFormCodec.additionalCessKey, additionalCess);
    }
    for (var i = 0; i < customFields.length; i++) {
      if (_changed('custom$i')) put('$i', customFields[i]);
    }
    return fields;
  }

  List<String> _keywords() => searchKeywords
      .split(',')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();

  static List<String> _slots(List<String> stored) {
    final values = ItemCustomFieldsCodec.emptyValues().toList();
    for (var i = 0; i < stored.length && i < values.length; i++) {
      values[i] = stored[i];
    }
    return values;
  }

  static double _number(String value) => double.tryParse(value.trim()) ?? 0;

  static String _formatNum(double? value) {
    if (value == null) return '';
    if (value == value.roundToDouble()) {
      return value.toStringAsFixed(0);
    }
    return value.toStringAsFixed(2);
  }

  /// Blank rather than `0` for values that are optional on an item.
  static String _formatOptional(double? value) =>
      value == null || value <= 0 ? '' : _formatNum(value);

  static PriceTaxMode _taxModeFromInclusive(bool? inclusive) {
    if (inclusive == true) return PriceTaxMode.withTax;
    return PriceTaxMode.withoutTax;
  }

  static String _taxModeStorage(PriceTaxMode mode) => switch (mode) {
    PriceTaxMode.withTax => 'with_tax',
    PriceTaxMode.withoutTax => 'without_tax',
  };

  /// Percentage is the stored default, so it is represented by no value.
  static String _kindStorage(PriceDiscountKind kind) =>
      kind == PriceDiscountKind.amount ? 'amount' : '';
}
