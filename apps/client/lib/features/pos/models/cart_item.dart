import 'package:billing_baba/features/pos/models/cart_line_additional_information.dart';
import 'package:billing_baba/features/pos/models/pos_item.dart';

class CartItem {
  CartItem({
    required this.item,
    required this.quantity,
    this.discountPercent = 0,
    this.allowInsufficientStock = false,
    this.unitPriceOverride,
    this.serverLineId,
    this.returnSourceLineId,
    this.returnSourceDocumentId,
    this.lineTaxPercent,
    this.lineTaxInclusive,
    List<String>? additionalInformationFields,
    String? additionalInformation,
  }) : additionalInformationFields = normalizeCartLineAdditionalFields(
         fields: additionalInformationFields,
         legacySingleLine: additionalInformation,
       );

  final PosItem item;
  final int quantity;
  final double discountPercent;

  /// When true, quantity is not capped by on-hand stock (negative stock on sale).
  final bool allowInsufficientStock;

  /// Per-line sale rate; falls back to [PosItem.price] when null.
  final double? unitPriceOverride;

  /// Existing server line id when editing a saved document.
  final String? serverLineId;

  /// Source sale line when building a sale return from original invoice(s).
  final String? returnSourceLineId;

  /// Original sale document id for [returnSourceLineId].
  final String? returnSourceDocumentId;

  /// GST rate saved on an existing document line (edits and returns); wins
  /// over the item's current master rate so saved bills keep their tax.
  final double? lineTaxPercent;

  /// Whether the saved line's price included tax; null uses the item's flag.
  final bool? lineTaxInclusive;

  /// GST rate before any bill-level override.
  double get taxPercent => lineTaxPercent ?? item.taxPercent;

  bool get priceIsTaxInclusive => lineTaxInclusive ?? item.priceIsTaxInclusive;

  /// Up to three values printed under the item on the bill.
  final List<String> additionalInformationFields;

  /// Combined bill text for display and legacy call sites.
  String get additionalInformation =>
      cartLineAdditionalInformationForBill(additionalInformationFields);

  double get unitPrice => unitPriceOverride ?? item.price;

  /// Catalog selling price before line-level discount (used for MRP/SP display).
  double get catalogUnitPrice => item.price;

  /// Baseline rate for applying or displaying line discounts.
  double get lineDiscountBaseUnitPrice {
    if (discountPercent > 0) return unitPrice;
    final catalog = catalogUnitPrice;
    if (catalog > 0 && unitPrice < catalog - 0.0001) return catalog;
    return unitPrice;
  }

  /// Rate charged after line discount (percent and/or reduced rate).
  double get effectiveUnitPrice =>
      discountPercent > 0 ? unitPrice * (1 - discountPercent / 100) : unitPrice;

  double get grossTotal => unitPrice * quantity;

  double get lineDiscountBaseGross => lineDiscountBaseUnitPrice * quantity;

  double get discountAmount => grossTotal * discountPercent / 100;

  /// Savings from line discount vs [lineDiscountBaseUnitPrice].
  double get lineDiscountSavings {
    if (discountPercent > 0) return discountAmount;
    final savingsPerUnit = lineDiscountBaseUnitPrice - unitPrice;
    if (savingsPerUnit <= 0.0001) return 0;
    return savingsPerUnit * quantity;
  }

  bool get hasLineDiscount => lineDiscountSavings > 0.0001;

  double get effectiveLineDiscountPercent {
    if (discountPercent > 0) return discountPercent.clamp(0, 100).toDouble();
    final base = lineDiscountBaseUnitPrice;
    if (base <= 0) return 0;
    final effective = effectiveUnitPrice;
    if (effective >= base - 0.0001) return 0;
    return ((base - effective) / base * 100).clamp(0, 100).toDouble();
  }

  double unitPriceForLineDiscountPercent(double percent) {
    final base = lineDiscountBaseUnitPrice;
    final clamped = percent.clamp(0, 100).toDouble();
    return base * (1 - clamped / 100);
  }

  double get lineTotal => effectiveUnitPrice * quantity;

  CartItem copyWith({
    PosItem? item,
    int? quantity,
    double? discountPercent,
    bool? allowInsufficientStock,
    double? unitPriceOverride,
    bool clearUnitPriceOverride = false,
    String? serverLineId,
    bool clearServerLineId = false,
    String? returnSourceLineId,
    bool clearReturnSourceLineId = false,
    String? returnSourceDocumentId,
    bool clearReturnSourceDocumentId = false,
    double? lineTaxPercent,
    bool? lineTaxInclusive,
    List<String>? additionalInformationFields,
  }) {
    return CartItem(
      item: item ?? this.item,
      quantity: quantity ?? this.quantity,
      discountPercent: discountPercent ?? this.discountPercent,
      allowInsufficientStock:
          allowInsufficientStock ?? this.allowInsufficientStock,
      unitPriceOverride: clearUnitPriceOverride
          ? null
          : (unitPriceOverride ?? this.unitPriceOverride),
      serverLineId: clearServerLineId
          ? null
          : (serverLineId ?? this.serverLineId),
      returnSourceLineId: clearReturnSourceLineId
          ? null
          : (returnSourceLineId ?? this.returnSourceLineId),
      returnSourceDocumentId: clearReturnSourceDocumentId
          ? null
          : (returnSourceDocumentId ?? this.returnSourceDocumentId),
      lineTaxPercent: lineTaxPercent ?? this.lineTaxPercent,
      lineTaxInclusive: lineTaxInclusive ?? this.lineTaxInclusive,
      additionalInformationFields:
          additionalInformationFields ?? this.additionalInformationFields,
    );
  }
}
