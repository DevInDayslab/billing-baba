class PosSaleLineItem {
  const PosSaleLineItem({
    required this.name,
    required this.quantity,
    required this.lineTotal,
    this.itemId,
    this.unit,
    this.unitPrice,
    this.additionalInformation,
    this.cgstAmount,
    this.sgstAmount,
    this.igstAmount,
  });

  final String name;
  final int quantity;
  final double lineTotal;
  final String? itemId;
  final String? unit;
  final double? unitPrice;
  final String? additionalInformation;
  final double? cgstAmount;
  final double? sgstAmount;
  final double? igstAmount;

  String get printableName {
    final extra = additionalInformation?.trim();
    if (extra == null || extra.isEmpty) return name;
    return '$name\n$extra';
  }
}
