import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:billing_baba/features/inventory/presentation/shared/batch_picker_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

StockBatch _b(String no, DateTime? exp, double qty) => StockBatch(
  identity: BatchIdentity(
    itemId: 'i1',
    godownId: 'g1',
    batchNo: no,
    expDate: exp,
  ),
  qtyRemaining: qty,
);

void main() {
  final today = DateTime(2026, 12, 7);
  final batches = [
    _b('OLD', DateTime(2026, 11, 30), 2),
    _b('NEW', DateTime(2027, 6, 30), 9),
  ];

  Future<List<StockBatch?>> pump(
    WidgetTester tester, {
    String batchNo = '',
    DateTime? expDate,
  }) async {
    final picked = <StockBatch?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BatchPickerField(
            batches: batches,
            batchNo: batchNo,
            expDate: expDate,
            today: today,
            onPicked: picked.add,
          ),
        ),
      ),
    );
    return picked;
  }

  testWidgets('shows a hint when nothing is chosen', (tester) async {
    await pump(tester);
    expect(find.text('Auto (earliest expiry)'), findsOneWidget);
  });

  testWidgets('lists batches with expiry and quantity and reports the pick', (
    tester,
  ) async {
    final picked = await pump(tester);
    await tester.tap(find.byType(BatchPickerField));
    await tester.pumpAndSettle();
    expect(find.textContaining('OLD'), findsOneWidget);
    expect(find.textContaining('/06/2027'), findsOneWidget);
    expect(find.textContaining('9 left'), findsOneWidget);

    await tester.tap(find.textContaining('NEW'));
    await tester.pumpAndSettle();
    expect(picked.single?.identity.batchNo, 'NEW');
  });

  testWidgets('choosing auto reports null', (tester) async {
    final picked = await pump(
      tester,
      batchNo: 'NEW',
      expDate: DateTime(2027, 6, 30),
    );
    await tester.tap(find.byType(BatchPickerField));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Auto (earliest expiry)').last);
    await tester.pumpAndSettle();
    expect(picked, [null]);
  });

  testWidgets('an expired selection is flagged', (tester) async {
    await pump(tester, batchNo: 'OLD', expDate: DateTime(2026, 11, 30));
    expect(find.text('Expired'), findsOneWidget);
  });

  testWidgets('a valid selection is not flagged', (tester) async {
    await pump(tester, batchNo: 'NEW', expDate: DateTime(2027, 6, 30));
    expect(find.text('Expired'), findsNothing);
  });
}
