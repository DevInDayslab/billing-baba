/// Line item selected for a POS return.
class ReturnItem {
  const ReturnItem({
    required this.itemId,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.unitPrice,
    required this.lineTotal,
    this.taxPercent = 0,
    this.priceIsTaxInclusive = true,
  });

  final String itemId;
  final String name;
  final int quantity;
  final String unit;
  final String unitPrice;

  /// Amount charged for the returned quantity, after line discount and before
  /// any tax added on top.
  final double lineTotal;

  /// GST rate the original sale charged on this line.
  final double taxPercent;

  /// Whether [lineTotal] already includes [taxPercent].
  final bool priceIsTaxInclusive;

  /// What the customer gets back for this line, tax included.
  double get refundTotal => priceIsTaxInclusive || taxPercent <= 0
      ? lineTotal
      : lineTotal * (1 + taxPercent / 100);
}
