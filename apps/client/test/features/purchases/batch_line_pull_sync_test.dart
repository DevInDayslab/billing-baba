import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/features/purchases/data/purchase_document_sync.dart';
import 'package:billing_baba/features/sales/data/sales_document_sync.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final at = DateTime.utc(2026, 12, 7);

  test('pulled purchase line keeps batch, expiry and mfg', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await PurchaseDocumentSync(db).applyChange(
      businessId: 'b1',
      entityType: 'purchase_document_lines',
      entityId: 'l1',
      syncVersion: 3,
      updatedAt: at,
      isDeleted: false,
      payload: {
        'purchase_document_id': 'p1',
        'item_id': 'i1',
        'quantity': '4',
        'unit': 'pcs',
        'unit_price': '2',
        'line_total': '8',
        'batch_no': 'B1',
        'exp_date': '2027-02-28',
        'mfg_date': '2026-02-01',
      },
    );
    final row = await (db.select(db.purchaseDocumentLinesLocal)
          ..where((t) => t.id.equals('l1')))
        .getSingle();
    expect(row.batchNo, 'B1');
    expect(row.expDate, '2027-02-28');
    expect(row.mfgDate, '2026-02-01');

    // A later pull that omits the keys leaves local values alone.
    await PurchaseDocumentSync(db).applyChange(
      businessId: 'b1',
      entityType: 'purchase_document_lines',
      entityId: 'l1',
      syncVersion: 4,
      updatedAt: at,
      isDeleted: false,
      payload: {'quantity': '5'},
    );
    final again = await (db.select(db.purchaseDocumentLinesLocal)
          ..where((t) => t.id.equals('l1')))
        .getSingle();
    expect(again.batchNo, 'B1');
    expect(again.quantity, '5');
  });

  test('pulled sale line keeps batch allocations', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    const alloc = '[{"batch_no":"A","qty":2.0}]';
    await SalesDocumentSync(db).applyChange(
      businessId: 'b1',
      entityType: 'sales_document_lines',
      entityId: 'l1',
      syncVersion: 3,
      updatedAt: at,
      isDeleted: false,
      payload: {
        'sales_document_id': 's1',
        'item_id': 'i1',
        'quantity': '2',
        'unit': 'pcs',
        'unit_price': '2',
        'line_total': '4',
        'batch_allocations': alloc,
      },
    );
    final row = await (db.select(db.salesDocumentLinesLocal)
          ..where((t) => t.id.equals('l1')))
        .getSingle();
    expect(row.batchAllocations, alloc);
  });
}
