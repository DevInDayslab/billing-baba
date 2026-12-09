class InventoryCategory {
  const InventoryCategory({
    required this.id,
    required this.name,
    this.itemCount = 0,
    this.isUncategorized = false,
    this.parentId,
  });

  final String id;
  final String name;
  final int itemCount;
  final bool isUncategorized;

  /// Parent category id for subcategories; null for top-level categories.
  final String? parentId;
}
