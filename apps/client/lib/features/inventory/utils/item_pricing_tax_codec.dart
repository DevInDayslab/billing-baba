import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/utils/item_inventory_tracking_codec.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_form_codec.dart';

/// Pricing tax modes and GST-inclusive sale rate stored in item `custom_fields`.
abstract final class ItemPricingTaxCodec {
  static const purchasePriceTaxModeKey = '_bb_purchase_price_tax_mode';
  static const salePriceTaxModeKey = '_bb_sale_price_tax_mode';
  static const gstInclusiveSalePriceKey = '_bb_gst_inclusive_sale_price';

  static PriceTaxMode? purchasePriceTaxModeFrom(Object? customFields) =>
      _readTaxMode(customFields, purchasePriceTaxModeKey);

  static PriceTaxMode? salePriceTaxModeFrom(Object? customFields) =>
      _readTaxMode(customFields, salePriceTaxModeKey);

  static ({
    bool? purchasePriceTaxInclusive,
    bool? salePriceTaxInclusive,
    double? gstInclusiveSalePrice,
  })
  readPricingFromCustomFields(Object? customFields) {
    final purchase = purchasePriceTaxModeFrom(customFields);
    final sale = salePriceTaxModeFrom(customFields);
    return (
      purchasePriceTaxInclusive: purchase == null
          ? null
          : purchase == PriceTaxMode.withTax,
      salePriceTaxInclusive: sale == null ? null : sale == PriceTaxMode.withTax,
      gstInclusiveSalePrice: gstInclusiveSalePriceFrom(customFields),
    );
  }

  static double? gstInclusiveSalePriceFrom(Object? customFields) {
    final map = _asStringMap(customFields);
    if (map == null) return null;
    final raw = map[gstInclusiveSalePriceKey]?.toString();
    if (raw == null || raw.trim().isEmpty) return null;
    return double.tryParse(raw.trim());
  }

  static void applyFormState(
    Map<String, String> target,
    AddItemFormState form,
  ) {
    target[purchasePriceTaxModeKey] = _taxModeStorage(
      form.purchasePriceTaxMode,
    );
    target[salePriceTaxModeKey] = _taxModeStorage(form.salePriceTaxMode);
    if (form.salePriceTaxMode == PriceTaxMode.withTax && form.salePrice > 0) {
      target[gstInclusiveSalePriceKey] = _formatPrice(form.salePrice);
    }
  }

  static void setGstInclusiveSalePrice(
    Map<String, String> target,
    double price,
  ) {
    target[gstInclusiveSalePriceKey] = _formatPrice(price);
    target[salePriceTaxModeKey] = _taxModeStorage(PriceTaxMode.withTax);
  }

  static Map<String, String> mergeWithFormCustomFields(
    AddItemFormState form,
  ) {
    final map = Map<String, String>.from(
      _encodeUserSlots(form.customFieldValues),
    );
    applyFormState(map, form);
    ItemPricingFormCodec.applyFormState(map, form);
    ItemInventoryTrackingCodec.applyFormState(map, form);
    return map;
  }

  static Map<String, String> mergeIntoExisting(
    Map<String, String>? existing,
    AddItemFormState form,
  ) {
    final map = Map<String, String>.from(existing ?? const {});
    for (final entry in _encodeUserSlots(form.customFieldValues).entries) {
      map[entry.key] = entry.value;
    }
    applyFormState(map, form);
    ItemPricingFormCodec.applyFormState(map, form);
    ItemInventoryTrackingCodec.applyFormState(map, form);
    return map;
  }

  static Map<String, String> mergeIntoDecodedCustomFields(
    Object? rawCustomFields,
    AddItemFormState form,
  ) {
    final decoded = decodeAllStringFields(rawCustomFields);
    return mergeIntoExisting(decoded, form);
  }

  static Map<String, String> decodeAllStringFields(Object? raw) {
    final map = _asStringMap(raw);
    if (map == null) return {};
    return map.map(
      (key, value) => MapEntry(key, value?.toString() ?? ''),
    );
  }

  static Map<String, String> _encodeUserSlots(List<String> values) {
    final map = <String, String>{};
    for (var i = 0; i < values.length; i++) {
      final v = values[i].trim();
      if (v.isNotEmpty) map['$i'] = v;
    }
    return map;
  }

  static PriceTaxMode? _readTaxMode(Object? raw, String key) {
    final map = _asStringMap(raw);
    if (map == null) return null;
    return _parseTaxMode(map[key]?.toString());
  }

  static PriceTaxMode? _parseTaxMode(String? raw) {
    final value = raw?.trim().toLowerCase();
    if (value == null || value.isEmpty) return null;
    return switch (value) {
      'with_tax' => PriceTaxMode.withTax,
      'with tax' => PriceTaxMode.withTax,
      'without_tax' => PriceTaxMode.withoutTax,
      'without tax' => PriceTaxMode.withoutTax,
      _ => null,
    };
  }

  static String _taxModeStorage(PriceTaxMode mode) => switch (mode) {
    PriceTaxMode.withTax => 'with_tax',
    PriceTaxMode.withoutTax => 'without_tax',
  };

  static String _formatPrice(double value) {
    if (value == value.roundToDouble()) {
      return value.toStringAsFixed(0);
    }
    return value.toStringAsFixed(2);
  }

  static Map<String, dynamic>? _asStringMap(Object? raw) {
    if (raw == null) return null;
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return raw.map((key, value) => MapEntry(key.toString(), value));
    }
    return null;
  }
}
