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

  test('batch on turns serial tracking off and drops serials', () {
    notifier.setBatchTrackingEnabled(true);
    final form = container.read(addItemFormProvider);
    expect(form.batchTrackingEnabled, isTrue);
    expect(form.serialTrackingEnabled, isFalse);
    expect(form.openingSerialNos, isEmpty);
  });

  test('serial on turns batch tracking off and drops batch rows', () {
    notifier
      ..setSerialTrackingEnabled(false)
      ..setBatchTrackingEnabled(true)
      ..setOpeningStockBatches([
        const OpeningStockBatchRow(id: 'a', batchNo: 'B1', openingQty: 4),
      ])
      ..setSerialTrackingEnabled(true);
    final form = container.read(addItemFormProvider);
    expect(form.serialTrackingEnabled, isTrue);
    expect(form.batchTrackingEnabled, isFalse);
    expect(form.openingStockBatches, isEmpty);
  });

  test('batch off leaves nothing behind', () {
    notifier
      ..setBatchTrackingEnabled(true)
      ..setOpeningStockBatches([
        const OpeningStockBatchRow(id: 'a', batchNo: 'B1', openingQty: 4),
      ])
      ..setBatchTrackingEnabled(false);
    final form = container.read(addItemFormProvider);
    expect(form.openingStockBatches, isEmpty);
    expect(form.openingQty, 0);
  });

  test('serial off clears serials and quantity', () {
    notifier.setSerialTrackingEnabled(false);
    final form = container.read(addItemFormProvider);
    expect(form.hasOpeningSerials, isFalse);
    expect(form.openingQty, 0);
  });
}
