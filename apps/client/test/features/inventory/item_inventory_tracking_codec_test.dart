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

  test('serial-only persists mode and opening serials, no batches', () {
    final map = <String, String>{};
    ItemInventoryTrackingCodec.applyFormState(
      map,
      const AddItemFormState(
        itemName: 'Phone',
        serialTrackingEnabled: true,
        openingSerialNos: ['S1', 'S2', 's1', ' '],
      ),
    );
    expect(map[ItemInventoryTrackingCodec.trackingModeKey], 'serial');
    expect(
      map.containsKey(ItemInventoryTrackingCodec.openingBatchesKey),
      isFalse,
    );
    expect(ItemInventoryTrackingCodec.openingSerialsFrom(map), ['S1', 'S2']);
    expect(ItemInventoryTrackingCodec.serialModeFrom(map), isTrue);
    expect(ItemInventoryTrackingCodec.batchModeFrom(map), isFalse);
  });

  test('batch and serial can both be on, serials live on batch rows', () {
    final map = <String, String>{};
    ItemInventoryTrackingCodec.applyFormState(
      map,
      const AddItemFormState(
        itemName: 'Phone',
        batchTrackingEnabled: true,
        serialTrackingEnabled: true,
        openingSerialNos: ['IGNORED'],
        openingStockBatches: [
          OpeningStockBatchRow(
            id: 'b1',
            batchNo: 'B-1',
            openingQty: 2,
            serialNos: ['A1', 'A2'],
          ),
        ],
      ),
    );
    expect(map[ItemInventoryTrackingCodec.trackingModeKey], 'batch,serial');
    expect(ItemInventoryTrackingCodec.batchModeFrom(map), isTrue);
    expect(ItemInventoryTrackingCodec.serialModeFrom(map), isTrue);
    // Flat serials are only for serial-only items.
    expect(
      map.containsKey(ItemInventoryTrackingCodec.openingSerialsKey),
      isFalse,
    );
    final rows = ItemInventoryTrackingCodec.openingBatchesFrom(map);
    expect(rows.single.serialNos, ['A1', 'A2']);
    expect(rows.single.batchNo, 'B-1');
  });

  test('serials on batch rows are dropped when serial tracking is off', () {
    final map = <String, String>{};
    ItemInventoryTrackingCodec.applyFormState(
      map,
      const AddItemFormState(
        itemName: 'Widget',
        batchTrackingEnabled: true,
        openingStockBatches: [
          OpeningStockBatchRow(id: 'b1', openingQty: 1, serialNos: ['X']),
        ],
      ),
    );
    expect(
      ItemInventoryTrackingCodec.openingBatchesFrom(map).single.serialNos,
      isEmpty,
    );
  });

  test('legacy single-value mode still reads back', () {
    expect(
      ItemInventoryTrackingCodec.serialModeFrom({
        ItemInventoryTrackingCodec.trackingModeKey: 'serial',
      }),
      isTrue,
    );
    expect(
      ItemInventoryTrackingCodec.batchModeFrom({
        ItemInventoryTrackingCodec.trackingModeKey: 'batch',
      }),
      isTrue,
    );
  });

  test('turning both trackings off clears every tracking key', () {
    final map = <String, String>{
      ItemInventoryTrackingCodec.trackingModeKey: 'batch,serial',
      ItemInventoryTrackingCodec.openingBatchesKey: '[]',
      ItemInventoryTrackingCodec.openingSerialsKey: '["A"]',
    };
    ItemInventoryTrackingCodec.applyFormState(
      map,
      const AddItemFormState(itemName: 'Widget'),
    );
    expect(map, isEmpty);
  });
}
