import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/utils/item_quantity_input.dart';
import 'package:billing_baba/shared/constants/item_price_limits.dart';

/// MRP / sale-price discount helpers for the add-item pricing tab.
abstract final class ItemPricingDiscount {
  static const maxPercentageDiscount = 100.0;

  /// Discount fields allow two decimal places (matches quantity decimal UX).
  static const maxDiscountDecimalPlaces = 2;

  static double roundDiscount(double value) {
    if (value.isNaN || value.isInfinite) return 0;
    return ItemQuantityInput.roundToPlaces(value, maxDiscountDecimalPlaces);
  }

  /// Text for MRP / sale discount controllers (empty when zero).
  static String formatDiscountForField(double value) {
    if (value == 0) return '';
    return ItemQuantityInput.formatDisplay(value, maxDiscountDecimalPlaces);
  }

  static const fieldKeyMrpSaleDiscount = 'mrp_sale_discount';
  static const fieldKeyMrpWholesaleDiscount = 'mrp_wholesale_discount';
  static const fieldKeySalePriceDiscount = 'sale_price_discount';

  /// When [kind] is percentage, returns a user-visible error if [value] exceeds 100.
  static String? percentageOverMaxError({
    required PriceDiscountKind kind,
    required double value,
  }) {
    if (kind != PriceDiscountKind.percentage) return null;
    if (value <= maxPercentageDiscount) return null;
    return 'The maximum you can enter is 100.';
  }

  static double saleFromMrp({
    required double mrp,
    required double discount,
    required PriceDiscountKind kind,
  }) {
    if (mrp <= 0 || discount <= 0) {
      return mrp > 0 ? ItemPriceLimits.roundAmount(mrp) : 0;
    }
    final resolvedDiscount = switch (kind) {
      PriceDiscountKind.percentage => roundDiscount(discount.clamp(0, 100)),
      PriceDiscountKind.amount => ItemPriceLimits.roundAmount(discount),
    };
    final raw = switch (kind) {
      PriceDiscountKind.percentage => mrp * (1 - resolvedDiscount / 100),
      PriceDiscountKind.amount =>
        (mrp - resolvedDiscount).clamp(0, double.infinity).toDouble(),
    };
    return ItemPriceLimits.roundAmount(raw);
  }

  static double percentFromMrp({
    required double mrp,
    required double salePrice,
  }) {
    if (mrp <= 0) return 0;
    final raw = (mrp - salePrice) / mrp * 100;
    if (raw.isNaN || raw.isInfinite) return 0;
    return roundDiscount(raw.clamp(0, 100));
  }

  /// Discount implied by [mrp] and [price], expressed in the chosen [kind]
  /// (₹ amount or %). Returns 0 when the price is cleared so clearing the
  /// price also clears the discount instead of showing a 100% discount.
  static double discountFromMrp({
    required double mrp,
    required double price,
    required PriceDiscountKind kind,
  }) {
    if (mrp <= 0 || price <= 0) return 0;
    return switch (kind) {
      PriceDiscountKind.percentage => percentFromMrp(
        mrp: mrp,
        salePrice: price,
      ),
      PriceDiscountKind.amount => roundDiscount(
        (mrp - price).clamp(0, double.infinity).toDouble(),
      ),
    };
  }

  static String labelForKind(PriceDiscountKind kind) => switch (kind) {
    PriceDiscountKind.percentage => 'Percentage',
    PriceDiscountKind.amount => 'Amount',
  };

  static PriceDiscountKind kindFromLabel(String label) => label == 'Amount'
      ? PriceDiscountKind.amount
      : PriceDiscountKind.percentage;

  static const discountKindLabels = ['Percentage', 'Amount'];
}
