import 'package:billing_baba/features/inventory/models/dto/movement_dto.dart';

/// Drops projected item-history rows when a persisted document movement exists.
///
/// Stored ledger ids are `doc-sale-{lineId}` / `doc-purchase-{lineId}`.
/// Projected ids are `proj-sale-{lineId}` / `proj-purchase-{lineId}`.
/// Merge-by-movement-id cannot collapse those pairs, so the same invoice
/// line would otherwise appear twice on the creating device.
abstract final class InventoryMovementListResolver {
  static const _saleStoredPrefix = 'doc-sale-';
  static const _purchaseStoredPrefix = 'doc-purchase-';
  static const _saleProjectedPrefix = 'proj-sale-';
  static const _purchaseProjectedPrefix = 'proj-purchase-';

  /// Returns [projected] without rows whose line id already has a stored
  /// `doc-*` movement. Projected-only rows (synced devices) are kept.
  static List<MovementDto> dropRedundantProjections({
    required List<MovementDto> stored,
    required List<MovementDto> projected,
  }) {
    if (projected.isEmpty) return projected;

    final persistedLineIds = <String>{};
    for (final movement in stored) {
      final lineId = _documentLineIdFromMovementId(movement.id);
      if (lineId != null) {
        persistedLineIds.add(lineId);
      }
    }
    if (persistedLineIds.isEmpty) return projected;

    return projected.where((movement) {
      final lineId = _projectedLineIdFromMovementId(movement.id);
      if (lineId == null) return true;
      return !persistedLineIds.contains(lineId);
    }).toList();
  }

  static String? _documentLineIdFromMovementId(String id) {
    if (id.startsWith(_saleStoredPrefix)) {
      return id.substring(_saleStoredPrefix.length);
    }
    if (id.startsWith(_purchaseStoredPrefix)) {
      return id.substring(_purchaseStoredPrefix.length);
    }
    return null;
  }

  static String? _projectedLineIdFromMovementId(String id) {
    if (id.startsWith(_saleProjectedPrefix)) {
      return id.substring(_saleProjectedPrefix.length);
    }
    if (id.startsWith(_purchaseProjectedPrefix)) {
      return id.substring(_purchaseProjectedPrefix.length);
    }
    return null;
  }
}
