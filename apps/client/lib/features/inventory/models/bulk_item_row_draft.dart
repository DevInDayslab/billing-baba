import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/requests/item_requests.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_tax_codec.dart';

/// Editable row state for Vyapar-style bulk update grids.
class BulkItemRowDraft {
  BulkItemRowDraft.fromItem(InventoryItem item)
    : itemId = item.id,
      name = item.name,
      categoryId = item.categoryId,
      hsnCode = item.hsnCode ?? '',
      itemCode = item.barcode ?? '',
      purchasePrice = _formatNum(item.purchasePrice),
      salePrice = _formatNum(item.salePrice),
      mrp = _formatNum(item.mrp),
      taxRate = item.defaultTaxRate?.toString() ?? '',
      purchaseTaxMode = _taxModeFromInclusive(item.purchasePriceTaxInclusive),
      saleTaxMode = _taxModeFromInclusive(item.salePriceTaxInclusive),
      openingQuantity = '',
      atPrice = '',
      asOfDate = DateTime.now(),
      currentQuantity = _formatNum(item.quantity),
      minStock = _formatNum(item.reorderLevel),
      location = '',
      _originalName = item.name,
      _originalCategoryId = item.categoryId,
      _originalHsn = item.hsnCode ?? '',
      _originalItemCode = item.barcode ?? '',
      _originalPurchasePrice = _formatNum(item.purchasePrice),
      _originalSalePrice = _formatNum(item.salePrice),
      _originalMrp = _formatNum(item.mrp),
      _originalTaxRate = item.defaultTaxRate?.toString() ?? '',
      _originalPurchaseTaxMode = _taxModeFromInclusive(
        item.purchasePriceTaxInclusive,
      ),
      _originalSaleTaxMode = _taxModeFromInclusive(item.salePriceTaxInclusive),
      _originalMinStock = _formatNum(item.reorderLevel);

  final String itemId;

  String name;
  String? categoryId;
  String hsnCode;
  String itemCode;
  String purchasePrice;
  String salePrice;
  String mrp;
  String taxRate;
  PriceTaxMode purchaseTaxMode;
  PriceTaxMode saleTaxMode;

  String openingQuantity;
  String atPrice;
  DateTime? asOfDate;
  final String currentQuantity;
  String minStock;
  String location;

  final String _originalName;
  final String? _originalCategoryId;
  final String _originalHsn;
  final String _originalItemCode;
  final String _originalPurchasePrice;
  final String _originalSalePrice;
  final String _originalMrp;
  final String _originalTaxRate;
  final PriceTaxMode _originalPurchaseTaxMode;
  final PriceTaxMode _originalSaleTaxMode;
  final String _originalMinStock;

  bool _openingTouched = false;
  bool _locationTouched = false;

  void markOpeningTouched() => _openingTouched = true;
  void markLocationTouched() => _locationTouched = true;

  int get pricingChangeCount {
    var count = 0;
    if (name.trim() != _originalName.trim()) count++;
    if (categoryId != _originalCategoryId) count++;
    if (hsnCode.trim() != _originalHsn.trim()) count++;
    if (purchasePrice.trim() != _originalPurchasePrice.trim()) count++;
    if (salePrice.trim() != _originalSalePrice.trim()) count++;
    if (mrp.trim() != _originalMrp.trim()) count++;
    if (taxRate.trim() != _originalTaxRate.trim()) count++;
    if (purchaseTaxMode != _originalPurchaseTaxMode) count++;
    if (saleTaxMode != _originalSaleTaxMode) count++;
    return count;
  }

  int get stockChangeCount {
    var count = 0;
    if (_openingTouched &&
        (openingQuantity.trim().isNotEmpty || atPrice.trim().isNotEmpty)) {
      count++;
    }
    if (minStock.trim() != _originalMinStock.trim()) count++;
    if (_locationTouched && location.trim().isNotEmpty) count++;
    return count;
  }

  int get itemInformationChangeCount {
    var count = 0;
    if (name.trim() != _originalName.trim()) count++;
    if (categoryId != _originalCategoryId) count++;
    if (hsnCode.trim() != _originalHsn.trim()) count++;
    if (itemCode.trim() != _originalItemCode.trim()) count++;
    return count;
  }

  bool get hasAnyChanges =>
      pricingChangeCount > 0 ||
      stockChangeCount > 0 ||
      itemInformationChangeCount > 0;

  bool get pricingTaxModesChanged =>
      purchaseTaxMode != _originalPurchaseTaxMode ||
      saleTaxMode != _originalSaleTaxMode;

  UpdateItemRequest? buildUpdateRequest({
    required String? apiCategoryId,
    required String? defaultGodownId,
    Map<String, String>? existingCustomFields,
  }) {
    if (!hasAnyChanges) return null;

    String? priceOrNull(String value) {
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    final categoryChanged = categoryId != _originalCategoryId;

    Map<String, String>? customFields;
    if (pricingTaxModesChanged && existingCustomFields != null) {
      customFields = Map<String, String>.from(existingCustomFields);
      customFields[ItemPricingTaxCodec.purchasePriceTaxModeKey] =
          _taxModeStorage(purchaseTaxMode);
      customFields[ItemPricingTaxCodec.salePriceTaxModeKey] =
          _taxModeStorage(saleTaxMode);
    }

    CreateItemLocationRequest? locationRequest;
    if (_locationTouched &&
        location.trim().isNotEmpty &&
        defaultGodownId != null) {
      locationRequest = CreateItemLocationRequest(
        godownId: defaultGodownId,
        rack: location.trim(),
      );
    }

    return UpdateItemRequest(
      name: name.trim() != _originalName.trim() ? name.trim() : null,
      hsnCode: hsnCode.trim() != _originalHsn.trim()
          ? (hsnCode.trim().isEmpty ? '' : hsnCode.trim())
          : null,
      barcode: itemCode.trim() != _originalItemCode.trim()
          ? (itemCode.trim().isEmpty ? '' : itemCode.trim())
          : null,
      categoryId: categoryChanged && categoryId != null ? apiCategoryId : null,
      clearCategory: categoryChanged && categoryId == null,
      salePrice: salePrice.trim() != _originalSalePrice.trim()
          ? priceOrNull(salePrice)
          : null,
      purchasePrice: purchasePrice.trim() != _originalPurchasePrice.trim()
          ? priceOrNull(purchasePrice)
          : null,
      mrp: mrp.trim() != _originalMrp.trim() ? priceOrNull(mrp) : null,
      defaultTaxRate: taxRate.trim() != _originalTaxRate.trim()
          ? (taxRate.trim().isEmpty ? null : taxRate.trim())
          : null,
      clearDefaultTaxRate:
          taxRate.trim().isEmpty && _originalTaxRate.trim().isNotEmpty,
      reorderLevel: minStock.trim() != _originalMinStock.trim()
          ? priceOrNull(minStock)
          : null,
      openingQuantity:
          _openingTouched && openingQuantity.trim().isNotEmpty
          ? openingQuantity.trim()
          : null,
      openingCostPerUnit: _openingTouched && atPrice.trim().isNotEmpty
          ? atPrice.trim()
          : null,
      openingGodownId:
          _openingTouched &&
              openingQuantity.trim().isNotEmpty &&
              defaultGodownId != null
          ? defaultGodownId
          : null,
      location: locationRequest,
      customFields: customFields,
    );
  }

  static String _formatNum(double? value) {
    if (value == null) return '';
    if (value == value.roundToDouble()) {
      return value.toStringAsFixed(0);
    }
    return value.toStringAsFixed(2);
  }

  static PriceTaxMode _taxModeFromInclusive(bool? inclusive) {
    if (inclusive == true) return PriceTaxMode.withTax;
    return PriceTaxMode.withoutTax;
  }

  static String _taxModeStorage(PriceTaxMode mode) => switch (mode) {
    PriceTaxMode.withTax => 'with_tax',
    PriceTaxMode.withoutTax => 'without_tax',
  };
}
