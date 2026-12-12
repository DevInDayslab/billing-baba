class PosItem {
  const PosItem({
    required this.id,
    required this.name,
    required this.sku,
    required this.price,
    this.purchasePrice,
    required this.stock,
    this.categoryId,
    this.categoryName = 'Uncategorized',
    this.mrp,
    this.unit = 'pcs',
    this.imageUrl,
    this.imageMediaAssetId,
    this.hsnCode,
    this.brandName,
    this.taxPercent = 0,
    this.priceIsTaxInclusive = true,
  });

  final String id;
  final String name;
  final String sku;
  final String? categoryId;
  final String categoryName;
  final double price;
  final double? purchasePrice;
  final double? mrp;
  final int stock;
  final String unit;
  final String? imageUrl;
  final String? imageMediaAssetId;
  final String? hsnCode;
  final String? brandName;

  /// The item's own GST rate (0 when none is set).
  final double taxPercent;

  /// Whether [price] already includes GST.
  final bool priceIsTaxInclusive;

  bool get isOutOfStock => stock <= 0;

  /// Used for category chip styling (prefers stable category id).
  String get categoryStyleKey => categoryId ?? categoryName;
}
