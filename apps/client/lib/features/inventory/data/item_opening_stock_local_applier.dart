import 'package:billing_baba/features/inventory/application/inventory_error_mapper.dart';
import 'package:billing_baba/features/inventory/data/godown_local_source.dart';
import 'package:billing_baba/features/inventory/data/inventory_stock_local_data_source.dart';
import 'package:billing_baba/features/inventory/models/dto/item_dto.dart';
import 'package:billing_baba/features/inventory/models/dto/item_summary_dto.dart';
import 'package:billing_baba/features/inventory/models/requests/item_requests.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

double _parseQty(String? value) => double.tryParse(value ?? '') ?? 0;

String _formatQty(double value) {
  if (value == value.roundToDouble()) {
    return value.toStringAsFixed(0);
  }
  return value.toStringAsFixed(4);
}

/// Applies Vyapar-style opening stock locally (movement + stock level) and
/// builds `opening_stock` summaries for item detail views.
class ItemOpeningStockLocalApplier {
  ItemOpeningStockLocalApplier({
    required InventoryStockLocalDataSource stockLocal,
    required GodownLocalSource godowns,
  }) : _stockLocal = stockLocal,
       _godowns = godowns;

  final InventoryStockLocalDataSource _stockLocal;
  final GodownLocalSource _godowns;

  Future<void> applyOnCreate({
    required String businessId,
    required String itemId,
    required CreateItemRequest request,
    required DateTime at,
    String? deviceId,
  }) async {
    if (!request.hasStockTracking || request.itemType == 'service') return;

    final openingQty = _parseQty(request.openingQuantity);
    if (openingQty <= 0) return;

    final godownId = await _resolveGodownId(
      businessId,
      request.openingGodownId ?? request.location?.godownId,
    );
    if (godownId == null || godownId.isEmpty) return;

    await _stockLocal.recordDocumentMovement(
      movementId: _uuid.v4(),
      businessId: businessId,
      itemId: itemId,
      godownId: godownId,
      movementType: 'opening',
      quantityDelta: openingQty,
      documentId: itemId,
      documentType: 'items',
      referenceType: 'items',
      createdAt: at,
      costPerUnit: request.openingCostPerUnit ?? request.purchasePrice,
      unit: request.baseUnit,
      deviceId: deviceId,
    );
  }

  Future<void> applyOnUpdate({
    required String businessId,
    required String itemId,
    required UpdateItemRequest request,
    required bool hasStockTracking,
    required String baseUnit,
    required DateTime at,
    String? deviceId,
  }) async {
    if (request.openingQuantity == null) return;
    if (!hasStockTracking) {
      throw const InventoryException(
        'Opening quantity is not allowed for items without stock tracking.',
      );
    }

    final openingQty = _parseQty(request.openingQuantity);
    if (openingQty <= 0) return;

    final godownId = await _resolveGodownId(
      businessId,
      request.openingGodownId ?? request.location?.godownId,
    );
    if (godownId == null || godownId.isEmpty) return;

    final currentStock = await _stockLocal.totalQuantityForItem(
      businessId: businessId,
      itemId: itemId,
    );
    final delta = openingQty - currentStock;
    if (delta.abs() < 0.0001) return;

    final hasOtherMovements = await _stockLocal.hasNonOpeningMovements(
      businessId: businessId,
      itemId: itemId,
    );
    if (hasOtherMovements) {
      throw const InventoryException(
        'Opening stock cannot be changed after other inventory transactions exist. Use Adjust Stock instead.',
      );
    }

    final movementType = currentStock == 0 && delta > 0
        ? 'opening'
        : 'adjustment';

    await _stockLocal.recordDocumentMovement(
      movementId: _uuid.v4(),
      businessId: businessId,
      itemId: itemId,
      godownId: godownId,
      movementType: movementType,
      quantityDelta: delta,
      documentId: itemId,
      documentType: 'items',
      referenceType: 'items',
      createdAt: at,
      costPerUnit: delta > 0
          ? (request.openingCostPerUnit ?? request.purchasePrice)
          : null,
      unit: baseUnit,
      deviceId: deviceId,
    );
  }

  Future<ItemDetailDto> enrichDetail({
    required String businessId,
    required ItemDetailDto detail,
  }) async {
    if (!detail.hasStockTracking || detail.itemType == 'service') {
      return detail;
    }

    final openingStock = await buildOpeningStockDto(
      businessId: businessId,
      itemId: detail.id,
    );
    if (openingStock == null) return detail;

    final totalQty = _parseQty(openingStock.totalQuantity);
    return detail.copyWith(
      openingStock: openingStock,
      quantity: totalQty > 0 ? openingStock.totalQuantity : detail.quantity,
    );
  }

  Future<OpeningStockDto?> buildOpeningStockDto({
    required String businessId,
    required String itemId,
  }) async {
    final rows = await _stockLocal.listStockLevelRowsForItem(
      businessId: businessId,
      itemId: itemId,
    );
    if (rows.isEmpty) return null;

    final godowns = <OpeningStockGodownDto>[];
    var total = 0.0;
    for (final row in rows) {
      final qty = _parseQty(row.currentQuantity);
      if (qty <= 0) continue;
      total += qty;
      final godown = await _godowns.getActiveDto(row.godownId);
      godowns.add(
        OpeningStockGodownDto(
          godownId: row.godownId,
          godownName: godown?.name ?? row.godownId,
          quantity: row.currentQuantity,
        ),
      );
    }

    if (total <= 0) return null;

    return OpeningStockDto(
      totalQuantity: _formatQty(total),
      godowns: godowns,
    );
  }

  Future<String?> _resolveGodownId(
    String businessId,
    String? preferredGodownId,
  ) async {
    final trimmed = preferredGodownId?.trim();
    if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    return _godowns.getDefaultGodownId(businessId);
  }

  static Map<String, dynamic> openingFieldsFromCreate(
    CreateItemRequest request,
  ) {
    return {
      if (request.openingQuantity != null)
        'opening_quantity': request.openingQuantity,
      if (request.openingCostPerUnit != null)
        'opening_cost_per_unit': request.openingCostPerUnit,
      if (request.openingGodownId != null)
        'opening_godown_id': request.openingGodownId,
      if (request.location != null) 'location': request.location!.toJson(),
    };
  }

  static Map<String, dynamic> openingFieldsFromUpdate(
    UpdateItemRequest request,
  ) {
    return {
      if (request.openingQuantity != null)
        'opening_quantity': request.openingQuantity,
      if (request.openingCostPerUnit != null)
        'opening_cost_per_unit': request.openingCostPerUnit,
      if (request.openingGodownId != null)
        'opening_godown_id': request.openingGodownId,
      if (request.location != null) 'location': request.location!.toJson(),
    };
  }
}
