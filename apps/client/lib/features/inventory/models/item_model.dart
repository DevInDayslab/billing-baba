import 'package:billing_baba/features/inventory/models/opening_stock_batch_row.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_form_codec.dart';

enum ItemType { product, service }

class InventoryItem {
  const InventoryItem({
    required this.id,
    required this.name,
    required this.type,
    this.quantity,
    this.salePrice,
    this.stockValue,
    this.categoryId,
    this.subcategoryId,
    this.availableForSale,
    this.reservedQuantity,
    this.description,
    this.hsnCode,
    this.barcode,
    this.brandId,
    this.baseUnitShortName,
    this.purchasePrice,
    this.mrp,
    this.reorderLevel,
    this.primaryImageUrl,
    this.isRawMaterial = false,
    this.shortName,
    this.alias,
    this.searchKeywords = const [],
    this.defaultTaxRate,
    this.alternativeItemIds = const [],
    this.purchasePriceTaxInclusive,
    this.salePriceTaxInclusive,
    this.gstInclusiveSalePrice,
    this.minWholesaleQty,
    this.pricingForm = const PricingFormSnapshot(),
    this.openingStockBatches = const [],
    this.customFieldValues = const [],
    this.customFieldSlots = const [],
  });

  final String id;

  /// Non-empty user-defined custom field values (colour, material, ...).
  /// Indexed by the search engine so they can be found from the item list.
  final List<String> customFieldValues;

  /// Custom field values by slot index, including empty slots.
  final List<String> customFieldSlots;
  final String name;
  final ItemType type;
  final double? quantity;
  final double? salePrice;
  final double? stockValue;
  final String? categoryId;
  final String? subcategoryId;
  final double? availableForSale;
  final double? reservedQuantity;
  final String? description;
  final String? hsnCode;
  final String? barcode;
  final String? brandId;
  final String? baseUnitShortName;
  final double? purchasePrice;
  final double? mrp;
  final double? reorderLevel;
  final String? primaryImageUrl;
  final bool isRawMaterial;
  final String? shortName;
  final String? alias;
  final List<String> searchKeywords;
  final double? defaultTaxRate;
  final List<String> alternativeItemIds;

  /// `false` when purchase price is stored excluding tax; `null` if unknown.
  final bool? purchasePriceTaxInclusive;

  /// `true` when sale price includes tax; `null` if unknown.
  final bool? salePriceTaxInclusive;

  /// GST-inclusive selling rate when sale price is ex-tax.
  final double? gstInclusiveSalePrice;

  /// Minimum qty on the sale line before [PriceTier.wholesale] applies.
  final double? minWholesaleQty;

  final PricingFormSnapshot pricingForm;
  final List<OpeningStockBatchRow> openingStockBatches;

  InventoryItem copyWith({
    String? id,
    String? name,
    ItemType? type,
    double? quantity,
    double? salePrice,
    double? stockValue,
    String? categoryId,
    String? subcategoryId,
    double? availableForSale,
    double? reservedQuantity,
    String? description,
    String? hsnCode,
    String? barcode,
    String? brandId,
    String? baseUnitShortName,
    double? purchasePrice,
    double? mrp,
    double? reorderLevel,
    String? primaryImageUrl,
    bool? isRawMaterial,
    String? shortName,
    String? alias,
    List<String>? searchKeywords,
    double? defaultTaxRate,
    List<String>? alternativeItemIds,
    bool? purchasePriceTaxInclusive,
    bool? salePriceTaxInclusive,
    double? gstInclusiveSalePrice,
    double? minWholesaleQty,
    PricingFormSnapshot? pricingForm,
    List<OpeningStockBatchRow>? openingStockBatches,
    List<String>? customFieldValues,
    List<String>? customFieldSlots,
  }) {
    return InventoryItem(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      quantity: quantity ?? this.quantity,
      salePrice: salePrice ?? this.salePrice,
      stockValue: stockValue ?? this.stockValue,
      categoryId: categoryId ?? this.categoryId,
      subcategoryId: subcategoryId ?? this.subcategoryId,
      availableForSale: availableForSale ?? this.availableForSale,
      reservedQuantity: reservedQuantity ?? this.reservedQuantity,
      description: description ?? this.description,
      hsnCode: hsnCode ?? this.hsnCode,
      barcode: barcode ?? this.barcode,
      brandId: brandId ?? this.brandId,
      baseUnitShortName: baseUnitShortName ?? this.baseUnitShortName,
      purchasePrice: purchasePrice ?? this.purchasePrice,
      mrp: mrp ?? this.mrp,
      reorderLevel: reorderLevel ?? this.reorderLevel,
      primaryImageUrl: primaryImageUrl ?? this.primaryImageUrl,
      isRawMaterial: isRawMaterial ?? this.isRawMaterial,
      shortName: shortName ?? this.shortName,
      alias: alias ?? this.alias,
      searchKeywords: searchKeywords ?? this.searchKeywords,
      defaultTaxRate: defaultTaxRate ?? this.defaultTaxRate,
      alternativeItemIds: alternativeItemIds ?? this.alternativeItemIds,
      purchasePriceTaxInclusive:
          purchasePriceTaxInclusive ?? this.purchasePriceTaxInclusive,
      salePriceTaxInclusive:
          salePriceTaxInclusive ?? this.salePriceTaxInclusive,
      gstInclusiveSalePrice:
          gstInclusiveSalePrice ?? this.gstInclusiveSalePrice,
      minWholesaleQty: minWholesaleQty ?? this.minWholesaleQty,
      pricingForm: pricingForm ?? this.pricingForm,
      openingStockBatches: openingStockBatches ?? this.openingStockBatches,
      customFieldValues: customFieldValues ?? this.customFieldValues,
      customFieldSlots: customFieldSlots ?? this.customFieldSlots,
    );
  }
}

/// Tax-mode labels for displaying an item's stored prices.
extension InventoryItemTaxLabels on InventoryItem {
  /// `' (with tax)'` / `' (without tax)'` for the sale price; empty when unknown.
  String get salePriceTaxSuffix => _taxSuffix(salePriceTaxInclusive);

  /// `' (with tax)'` / `' (without tax)'` for the purchase price; empty when
  /// unknown.
  String get purchasePriceTaxSuffix => _taxSuffix(purchasePriceTaxInclusive);
}

String _taxSuffix(bool? inclusive) => switch (inclusive) {
  true => ' (with tax)',
  false => ' (without tax)',
  null => '',
};
