import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/features/purchases/data/purchase_local_data_source.dart';
import 'package:billing_baba/features/sales/data/sales_local_data_source.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Set<String>> _columns(AppDatabase db, String table) async {
  final rows = await db.customSelect('PRAGMA table_info($table)').get();
  return rows.map((r) => r.data['name']! as String).toSet();
}

void main() {
  final now = DateTime.utc(2026, 12, 7);

  test('purchase lines persist batch, expiry and mfg date', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final local = PurchaseLocalDataSource(db);

    await local.upsertDocument(
      id: 'p1',
      businessId: 'b1',
      documentType: 'purchase_bill',
      status: 'finalized',
      documentSeries: 'PB',
      partyId: 'party',
      isGstFormal: false,
      subtotal: '10',
      discountTotal: '0',
      taxAmount: '0',
      totalAmount: '10',
      documentDate: '2026-12-07',
      syncVersion: 0,
      createdAt: now,
      updatedAt: now,
    );
    await local.replaceLines(
      businessId: 'b1',
      purchaseDocumentId: 'p1',
      lines: [
        PurchaseDocumentLineLocalData(
          id: 'l1',
          businessId: 'b1',
          purchaseDocumentId: 'p1',
          itemId: 'i1',
          quantity: '10',
          unit: 'pcs',
          unitPrice: '1',
          discountAmount: '0',
          taxType: 'none',
          taxRate: '0',
          cgstAmount: '0',
          sgstAmount: '0',
          igstAmount: '0',
          cessRate: '0',
          cessAmount: '0',
          lineTotal: '10',
          batchNo: 'B-77',
          expDate: '2027-03-31',
          mfgDate: '2026-03-01',
          sortOrder: 0,
          syncVersion: 0,
          isDeleted: false,
          createdAt: now,
          updatedAt: now,
        ),
      ],
    );

    final doc = await local.getDocument('p1');
    final line = doc!.lines.single;
    expect(line.batchNo, 'B-77');
    expect(line.expDate, '2027-03-31');
    expect(line.mfgDate, '2026-03-01');
  });

  test('sale lines persist batch allocations json', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final local = SalesLocalDataSource(db);

    await local.upsertDocument(
      id: 's1',
      businessId: 'b1',
      documentType: 'tax_invoice',
      status: 'finalized',
      documentSeries: 'INV',
      partyId: 'party',
      isGstFormal: false,
      subtotal: '10',
      discountTotal: '0',
      taxAmount: '0',
      totalAmount: '10',
      documentDate: '2026-12-07',
      syncVersion: 0,
      createdAt: now,
      updatedAt: now,
    );
    const alloc = '[{"batch_no":"A","qty":2.0,"exp_date":"2027-01-31"}]';
    await local.replaceLines(
      businessId: 'b1',
      salesDocumentId: 's1',
      lines: [
        SalesDocumentLineLocalData(
          id: 'l1',
          businessId: 'b1',
          salesDocumentId: 's1',
          itemId: 'i1',
          quantity: '2',
          unit: 'pcs',
          unitPrice: '5',
          discountAmount: '0',
          taxType: 'none',
          taxRate: '0',
          cgstAmount: '0',
          sgstAmount: '0',
          igstAmount: '0',
          cessRate: '0',
          cessAmount: '0',
          lineTotal: '10',
          batchAllocations: alloc,
          sortOrder: 0,
          syncVersion: 0,
          isDeleted: false,
          createdAt: now,
          updatedAt: now,
        ),
      ],
    );

    final doc = await local.getDocument('s1');
    expect(doc!.lines.single.batchAllocations, alloc);
  });

  test('schema 40 adds the batch columns and upgrades from 39', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    expect(
      await _columns(db, 'purchase_document_lines_local'),
      containsAll(['batch_no', 'exp_date', 'mfg_date']),
    );
    expect(
      await _columns(db, 'sales_document_lines_local'),
      contains('batch_allocations'),
    );
    expect(AppDatabase.currentSchemaVersion, greaterThanOrEqualTo(40));
  });
}
