import 'package:billing_baba/features/inventory/application/available_batches_provider.dart';
import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_batch_cell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

StockBatch _b(String no, DateTime? exp, double qty) => StockBatch(
  identity: BatchIdentity(itemId: 'i1', godownId: 'g1', batchNo: no, expDate: exp),
  qtyRemaining: qty,
);

Future<List<SaleLineItem>> _pump(
  WidgetTester tester, {
  required SaleLineItem item,
  required List<StockBatch> batches,
}) async {
  final changes = <SaleLineItem>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        availableBatchesProvider('i1').overrideWith((ref) async => batches),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SaleBatchCell(
            item: item,
            onChanged: changes.add,
            fallback: const Text('free text'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return changes;
}

void main() {
  testWidgets('falls back to free text when the item has no batches', (
    tester,
  ) async {
    await _pump(
      tester,
      item: const SaleLineItem(id: 'l', itemId: 'i1'),
      batches: const [],
    );
    expect(find.text('free text'), findsOneWidget);
  });

  testWidgets('falls back when the line has no catalog item', (tester) async {
    await _pump(
      tester,
      item: const SaleLineItem(id: 'l'),
      batches: [_b('A', DateTime(2027, 1, 31), 3)],
    );
    expect(find.text('free text'), findsOneWidget);
  });

  testWidgets('picking a batch writes its number and expiry on the line', (
    tester,
  ) async {
    final changes = await _pump(
      tester,
      item: const SaleLineItem(id: 'l', itemId: 'i1'),
      batches: [_b('A', DateTime(2027, 1, 31), 3)],
    );
    await tester.tap(find.byType(PopupMenuButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('3 left'));
    await tester.pumpAndSettle();
    expect(changes.single.batchNo, 'A');
    expect(changes.single.expDate, DateTime(2027, 1, 31));
  });

  testWidgets('choosing auto clears batch and expiry', (tester) async {
    final changes = await _pump(
      tester,
      item: SaleLineItem(
        id: 'l',
        itemId: 'i1',
        batchNo: 'A',
        expDate: DateTime(2027, 1, 31),
      ),
      batches: [_b('A', DateTime(2027, 1, 31), 3)],
    );
    await tester.tap(find.byType(PopupMenuButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Auto (earliest expiry)'));
    await tester.pumpAndSettle();
    expect(changes.single.batchNo, '');
    expect(changes.single.expDate, isNull);
  });
}
