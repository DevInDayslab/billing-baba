import 'package:billing_baba/features/inventory/application/add_item_form_provider.dart';
import 'package:billing_baba/features/inventory/models/opening_stock_batch_row.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ProviderContainer container;
  late AddItemForm notifier;

  setUp(() {
    container = ProviderContainer();
    addTearDown(container.dispose);
    notifier = container.read(addItemFormProvider.notifier)
      ..setSerialTrackingEnabled(true)
      ..setOpeningSerialNos(['S1', 'S2', 'S3']);
  });

  test('batch on keeps flat serials by moving them into a batch row', () {
    notifier.setBatchTrackingEnabled(true);
    final form = container.read(addItemFormProvider);
    expect(form.openingSerialNos, isEmpty);
    expect(form.openingStockBatches.single.serialNos, ['S1', 'S2', 'S3']);
    expect(form.openingQty, 3);
    expect(form.serialTrackingEnabled, isTrue);
  });

  test('batch off flattens batch serials back, qty follows the count', () {
    notifier
      ..setBatchTrackingEnabled(true)
      ..setOpeningStockBatches([
        const OpeningStockBatchRow(
          id: 'a',
          batchNo: 'B1',
          openingQty: 2,
          serialNos: ['S1', 'S2'],
        ),
        const OpeningStockBatchRow(
          id: 'b',
          batchNo: 'B2',
          openingQty: 1,
          serialNos: ['S3'],
        ),
      ])
      ..setBatchTrackingEnabled(false);
    final form = container.read(addItemFormProvider);
    expect(form.openingStockBatches, isEmpty);
    expect(form.openingSerialNos, ['S1', 'S2', 'S3']);
    expect(form.openingQty, 3);
  });

  test('batch off without serial tracking leaves nothing behind', () {
    notifier
      ..setSerialTrackingEnabled(false)
      ..setBatchTrackingEnabled(true)
      ..setOpeningStockBatches([
        const OpeningStockBatchRow(id: 'a', batchNo: 'B1', openingQty: 4),
      ])
      ..setBatchTrackingEnabled(false);
    final form = container.read(addItemFormProvider);
    expect(form.openingStockBatches, isEmpty);
    expect(form.openingSerialNos, isEmpty);
    expect(form.openingQty, 0);
  });

  test('serial off clears serials, in batches too', () {
    notifier
      ..setBatchTrackingEnabled(true)
      ..setSerialTrackingEnabled(false);
    final form = container.read(addItemFormProvider);
    expect(form.hasOpeningSerials, isFalse);
  });
}
