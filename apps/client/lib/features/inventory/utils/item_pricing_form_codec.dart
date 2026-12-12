import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/utils/item_pricing_tax_codec.dart';
import 'package:billing_baba/features/pricing/models/price_tier.dart';

/// MRP discounts, min wholesale qty, and wholesale tax mode in item `custom_fields`.
abstract final class ItemPricingFormCodec {
  static const mrpSaleDiscountKey = '_bb_mrp_sale_discount';
  static const mrpSaleDiscountKindKey = '_bb_mrp_sale_discount_kind';
  static const mrpWholesaleDiscountKey = '_bb_mrp_wholesale_discount';
  static const mrpWholesaleDiscountKindKey = '_bb_mrp_wholesale_discount_kind';
  static const salePriceDiscountKey = '_bb_sale_price_discount';
  static const salePriceDiscountKindKey = '_bb_sale_price_discount_kind';
  static const minWholesaleQtyKey = '_bb_min_wholesale_qty';
  static const minWholesaleQtyUnitIdKey = '_bb_min_wholesale_qty_unit_id';
  static const wholesalePriceTaxModeKey = '_bb_wholesale_price_tax_mode';
  static const onlineStorePriceKey = '_bb_online_store_price';
  static const onlineStoreVariableTierKey = '_bb_online_store_variable_tier';
  static const onlineStoreWholesalePriceKey =
      '_bb_online_store_price_wholesale';
  static const additionalCessKey = '_bb_additional_cess';
  static const onlineStoreDescriptionKey = '_bb_online_store_description';

  static void applyFormState(
    Map<String, String> target,
    AddItemFormState form,
  ) {
    _writeDouble(target, mrpSaleDiscountKey, form.mrpSaleDiscount);
    _writeDiscountKind(
      target,
      mrpSaleDiscountKindKey,
      form.mrpSaleDiscountKind,
    );
    _writeDouble(target, mrpWholesaleDiscountKey, form.mrpWholesaleDiscount);
    _writeDiscountKind(
      target,
      mrpWholesaleDiscountKindKey,
      form.mrpWholesaleDiscountKind,
    );
    _writeDouble(target, salePriceDiscountKey, form.salePriceDiscount);
    _writeDiscountKind(
      target,
      salePriceDiscountKindKey,
      form.salePriceDiscountKind,
    );
    _writeDouble(target, minWholesaleQtyKey, form.minWholesaleQty);
    final minUnitId = form.minWholesaleQtyUnitId?.trim();
    if (minUnitId != null && minUnitId.isNotEmpty) {
      target[minWholesaleQtyUnitIdKey] = minUnitId;
    } else {
      target.remove(minWholesaleQtyUnitIdKey);
    }
    target[wholesalePriceTaxModeKey] = _taxModeStorage(
      form.wholesalePriceTaxMode,
    );
    _writeDouble(target, onlineStorePriceKey, form.onlineStorePrice);
    _writeDouble(target, additionalCessKey, form.additionalCess);
    final onlineDescription = form.onlineStoreDescription.trim();
    if (onlineDescription.isEmpty) {
      target.remove(onlineStoreDescriptionKey);
    } else {
      target[onlineStoreDescriptionKey] = onlineDescription;
    }
    if (form.onlineStoreVariableTier) {
      target[onlineStoreVariableTierKey] = '1';
      _writeDouble(
        target,
        onlineStoreWholesalePriceKey,
        form.onlineStoreWholesalePrice,
      );
    } else {
      target.remove(onlineStoreVariableTierKey);
      target.remove(onlineStoreWholesalePriceKey);
    }
  }

  static PricingFormSnapshot readFrom(Object? customFields) {
    final map = ItemPricingTaxCodec.decodeAllStringFields(customFields);
    if (map.isEmpty) return const PricingFormSnapshot();

    return PricingFormSnapshot(
      mrpSaleDiscount: _readDouble(map[mrpSaleDiscountKey]),
      mrpSaleDiscountKind: _readDiscountKind(map[mrpSaleDiscountKindKey]),
      mrpWholesaleDiscount: _readDouble(map[mrpWholesaleDiscountKey]),
      mrpWholesaleDiscountKind: _readDiscountKind(
        map[mrpWholesaleDiscountKindKey],
      ),
      salePriceDiscount: _readDouble(map[salePriceDiscountKey]),
      salePriceDiscountKind: _readDiscountKind(map[salePriceDiscountKindKey]),
      minWholesaleQty: _readDouble(map[minWholesaleQtyKey]),
      minWholesaleQtyUnitId: _emptyToNull(map[minWholesaleQtyUnitIdKey]),
      wholesalePriceTaxMode: _readTaxMode(map[wholesalePriceTaxModeKey]),
      onlineStorePrice: _readDouble(map[onlineStorePriceKey]),
      onlineStoreVariableTier: map[onlineStoreVariableTierKey] == '1',
      onlineStoreWholesalePrice: _readDouble(map[onlineStoreWholesalePriceKey]),
      additionalCess: _readDouble(map[additionalCessKey]),
      onlineStoreDescription: _emptyToNull(map[onlineStoreDescriptionKey]),
    );
  }

  static void _writeDouble(
    Map<String, String> target,
    String key,
    double value,
  ) {
    if (value <= 0) {
      target.remove(key);
      return;
    }
    target[key] = _formatNumber(value);
  }

  static void _writeDiscountKind(
    Map<String, String> target,
    String key,
    PriceDiscountKind kind,
  ) {
    if (kind == PriceDiscountKind.percentage) {
      target.remove(key);
      return;
    }
    target[key] = 'amount';
  }

  static double? _readDouble(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    return double.tryParse(raw.trim());
  }

  static PriceDiscountKind? _readDiscountKind(String? raw) {
    final value = raw?.trim().toLowerCase();
    if (value == null || value.isEmpty || value == 'percentage') {
      return PriceDiscountKind.percentage;
    }
    if (value == 'amount') return PriceDiscountKind.amount;
    return null;
  }

  static PriceTaxMode? _readTaxMode(String? raw) {
    final value = raw?.trim().toLowerCase();
    if (value == null || value.isEmpty) return null;
    return switch (value) {
      'with_tax' => PriceTaxMode.withTax,
      'without_tax' => PriceTaxMode.withoutTax,
      _ => null,
    };
  }

  static String _taxModeStorage(PriceTaxMode mode) => switch (mode) {
    PriceTaxMode.withTax => 'with_tax',
    PriceTaxMode.withoutTax => 'without_tax',
  };

  static String _formatNumber(double value) {
    if (value == value.roundToDouble()) {
      return value.toStringAsFixed(0);
    }
    return value.toStringAsFixed(4).replaceAll(RegExp(r'\.?0+$'), '');
  }

  static String? _emptyToNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }
}

class PricingFormSnapshot {
  const PricingFormSnapshot({
    this.mrpSaleDiscount,
    this.mrpSaleDiscountKind,
    this.mrpWholesaleDiscount,
    this.mrpWholesaleDiscountKind,
    this.salePriceDiscount,
    this.salePriceDiscountKind,
    this.minWholesaleQty,
    this.minWholesaleQtyUnitId,
    this.wholesalePriceTaxMode,
    this.onlineStorePrice,
    this.onlineStoreVariableTier = false,
    this.onlineStoreWholesalePrice,
    this.additionalCess,
    this.onlineStoreDescription,
  });

  final double? mrpSaleDiscount;
  final PriceDiscountKind? mrpSaleDiscountKind;
  final double? mrpWholesaleDiscount;
  final PriceDiscountKind? mrpWholesaleDiscountKind;
  final double? salePriceDiscount;
  final PriceDiscountKind? salePriceDiscountKind;
  final double? minWholesaleQty;
  final String? minWholesaleQtyUnitId;
  final PriceTaxMode? wholesalePriceTaxMode;
  final double? onlineStorePrice;

  /// When true, the online store price differs by the party's price tier.
  final bool onlineStoreVariableTier;
  final double? onlineStoreWholesalePrice;
  final double? additionalCess;
  final String? onlineStoreDescription;

  /// Online store price for a party on [partyTier], or null when none is set.
  ///
  /// Without variable tier pricing every party gets [onlineStorePrice]. With it,
  /// wholesale parties get [onlineStoreWholesalePrice] (falling back to the
  /// base price when that is empty) and everyone else gets the base price.
  double? onlineStorePriceFor(String? partyTier) {
    final base = (onlineStorePrice ?? 0) > 0 ? onlineStorePrice : null;
    if (!onlineStoreVariableTier) return base;
    final tier = PriceTier.normalizeTierKey(partyTier);
    if (tier == PriceTier.wholesale && (onlineStoreWholesalePrice ?? 0) > 0) {
      return onlineStoreWholesalePrice;
    }
    return base;
  }

  bool get hasAny =>
      mrpSaleDiscount != null ||
      mrpWholesaleDiscount != null ||
      salePriceDiscount != null ||
      minWholesaleQty != null ||
      minWholesaleQtyUnitId != null ||
      wholesalePriceTaxMode != null ||
      onlineStorePrice != null ||
      onlineStoreVariableTier ||
      onlineStoreWholesalePrice != null ||
      additionalCess != null ||
      onlineStoreDescription != null;
}
