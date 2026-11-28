import 'package:billing_baba/features/inventory/data/models/item_recommendations_dto.dart';
import 'package:billing_baba/features/pos/models/pos_item.dart';

PosItem posItemFromRecommendation(
  RecommendedItemDto recommendation, {
  PosItem? reference,
}) {
  return PosItem(
    id: recommendation.id,
    name: recommendation.name,
    sku: recommendation.barcode ?? '',
    categoryName:
        recommendation.categoryName ??
        reference?.categoryName ??
        'Uncategorized',
    price: recommendation.salePrice,
    stock: recommendation.stockQuantity.toInt(),
    unit: reference?.unit ?? 'pcs',
    brandName: recommendation.brandName ?? reference?.brandName,
  );
}
