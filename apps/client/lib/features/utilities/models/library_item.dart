/// An item in the Billing Baba master library (global, not business-scoped).
class LibraryItem {
  const LibraryItem({
    required this.id,
    required this.industry,
    required this.category,
    required this.name,
    required this.salePrice,
    this.brand,
    this.mrp,
    this.hsnCode,
    this.taxRate,
    this.baseUnit = 'pcs',
  });

  factory LibraryItem.fromJson(Map<String, dynamic> json) {
    return LibraryItem(
      id: json['id'] as String,
      industry: json['industry'] as String? ?? '',
      category: json['category'] as String? ?? '',
      brand: json['brand'] as String?,
      name: json['name'] as String? ?? '',
      mrp: _toDouble(json['mrp']),
      salePrice: _toDouble(json['salePrice']) ?? 0,
      hsnCode: json['hsnCode'] as String?,
      taxRate: _toDouble(json['taxRate']),
      baseUnit: json['baseUnit'] as String? ?? 'pcs',
    );
  }

  final String id;
  final String industry;
  final String category;
  final String? brand;
  final String name;
  final double? mrp;
  final double salePrice;
  final String? hsnCode;
  final double? taxRate;
  final String baseUnit;

  static double? _toDouble(Object? value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }
}

class LibraryIndustry {
  const LibraryIndustry({required this.name, required this.itemCount});

  factory LibraryIndustry.fromJson(Map<String, dynamic> json) {
    return LibraryIndustry(
      name: json['industry'] as String? ?? '',
      itemCount: (json['itemCount'] as num?)?.toInt() ?? 0,
    );
  }

  final String name;
  final int itemCount;
}

class LibraryCategory {
  const LibraryCategory({required this.name, required this.itemCount});

  factory LibraryCategory.fromJson(Map<String, dynamic> json) {
    return LibraryCategory(
      name: json['category'] as String? ?? '',
      itemCount: (json['itemCount'] as num?)?.toInt() ?? 0,
    );
  }

  final String name;
  final int itemCount;
}
