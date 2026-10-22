import 'package:billing_baba/features/inventory/data/inventory_movement_list_resolver.dart';
import 'package:billing_baba/features/inventory/models/dto/movement_dto.dart';
import 'package:flutter_test/flutter_test.dart';

MovementDto _movement({
  required String id,
  String quantityDelta = '-1',
}) {
  return MovementDto(
    id: id,
    itemId: 'item-1',
    itemName: 'Widget',
    godownId: 'godown-1',
    godownName: 'Main Warehouse',
    movementType: 'sale',
    quantityDelta: quantityDelta,
    createdAt: '2026-10-21T15:21:00.000Z',
    referenceId: 'doc-1',
    referenceType: 'sales_documents',
    referenceNumber: 'INV154',
  );
}

void main() {
  group('InventoryMovementListResolver.dropRedundantProjections', () {
    test('keeps stored doc-sale and drops matching proj-sale', () {
      final stored = [_movement(id: 'doc-sale-line1')];
      final projected = [_movement(id: 'proj-sale-line1')];

      final result = InventoryMovementListResolver.dropRedundantProjections(
        stored: stored,
        projected: projected,
      );

      expect(result, isEmpty);
    });

    test('keeps projected row when no stored doc-* exists', () {
      final projected = [_movement(id: 'proj-sale-line1')];

      final result = InventoryMovementListResolver.dropRedundantProjections(
        stored: const [],
        projected: projected,
      );

      expect(result, hasLength(1));
      expect(result.single.id, 'proj-sale-line1');
    });

    test('keeps stored doc-purchase and drops matching proj-purchase', () {
      final stored = [_movement(id: 'doc-purchase-line9')];
      final projected = [_movement(id: 'proj-purchase-line9')];

      final result = InventoryMovementListResolver.dropRedundantProjections(
        stored: stored,
        projected: projected,
      );

      expect(result, isEmpty);
    });

    test('does not drop projected rows for a different line id', () {
      final stored = [_movement(id: 'doc-sale-line1')];
      final projected = [_movement(id: 'proj-sale-line2')];

      final result = InventoryMovementListResolver.dropRedundantProjections(
        stored: stored,
        projected: projected,
      );

      expect(result, hasLength(1));
      expect(result.single.id, 'proj-sale-line2');
    });
  });
}
