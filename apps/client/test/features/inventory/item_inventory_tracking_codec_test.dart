import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/opening_stock_batch_row.dart';
import 'package:billing_baba/features/inventory/utils/item_inventory_tracking_codec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('persists batch mode and opening batches in custom fields', () {
    final map = <String, String>{};
    const form = AddItemFormState(
      itemName: 'Widget',
      batchTrackingEnabled: true,
      openingStockBatches: [
        OpeningStockBatchRow(
          id: 'b1',
          batchNo: 'B-01',
          openingQty: 5,
        ),
      ],
    );
    ItemInventoryTrackingCodec.applyFormState(map, form);
    expect(map[ItemInventoryTrackingCodec.trackingModeKey], 'batch');
    expect(
      map.containsKey(ItemInventoryTrackingCodec.openingBatchesKey),
      isTrue,
    );

    final batches = ItemInventoryTrackingCodec.openingBatchesFrom(map);
    expect(batches, hasLength(1));
    expect(batches.first.batchNo, 'B-01');
    expect(batches.first.openingQty, 5);
  });

  test('persists per-batch MRP when set', () {
    final map = <String, String>{};
    const form = AddItemFormState(
      itemName: 'Widget',
      batchTrackingEnabled: true,
      openingStockBatches: [
        OpeningStockBatchRow(
          id: 'b1',
          batchNo: 'B-02',
          openingQty: 3,
          mrp: 48,
        ),
      ],
    );
    ItemInventoryTrackingCodec.applyFormState(map, form);
    final batches = ItemInventoryTrackingCodec.openingBatchesFrom(map);
    expect(batches.first.mrp, 48);
  });

  test('serial and batch modes are mutually exclusive in payload', () {
    final map = <String, String>{};
    ItemInventoryTrackingCodec.applyFormState(
      map,
      const AddItemFormState(
        itemName: 'Phone',
        serialTrackingEnabled: true,
        batchTrackingEnabled: false,
      ),
    );
    expect(map[ItemInventoryTrackingCodec.trackingModeKey], 'serial');
    expect(
      map.containsKey(ItemInventoryTrackingCodec.openingBatchesKey),
      isFalse,
    );
  });
}
