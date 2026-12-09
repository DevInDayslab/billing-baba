import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/features/inventory/data/expiring_stock_loader.dart';
import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:billing_baba/features/purchases/data/purchase_local_data_source.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const _biz = 'b1';
final _now = DateTime.utc(2026, 12, 7);

Future<void> _item(AppDatabase db, String id, String name) => db
    .into(db.itemsLocal)
    .insert(
      ItemsLocalCompanion.insert(
        id: id,
        businessId: _biz,
        name: name,
        createdAt: _now,
        updatedAt: _now,
      ),
    );

Future<void> _bill(
  AppDatabase db,
  String id, {
  required String item,
  required String batch,
  required String exp,
  String qty = '4',
}) async {
  final local = PurchaseLocalDataSource(db);
  await local.upsertDocument(
    id: id,
    businessId: _biz,
    documentType: 'purchase_bill',
    status: 'finalized',
    documentSeries: 'PB',
    partyId: 'p',
    isGstFormal: false,
    subtotal: '0',
    discountTotal: '0',
    taxAmount: '0',
    totalAmount: '0',
    documentDate: '2026-12-01',
    godownId: 'g1',
    syncVersion: 0,
    createdAt: _now,
    updatedAt: _now,
  );
  await local.replaceLines(
    businessId: _biz,
    purchaseDocumentId: id,
    lines: [
      PurchaseDocumentLineLocalData(
        id: '$id-l',
        businessId: _biz,
        purchaseDocumentId: id,
        itemId: item,
        quantity: qty,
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
        lineTotal: '0',
        batchNo: batch,
        expDate: exp,
        sortOrder: 0,
        syncVersion: 0,
        isDeleted: false,
        createdAt: _now,
        updatedAt: _now,
      ),
    ],
  );
}

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test(
    'lists named expiring batches inside the window, soonest first',
    () async {
      await _item(db, 'i1', 'Syrup');
      await _item(db, 'i2', 'Tablet');
      await _bill(db, 'p1', item: 'i1', batch: 'S1', exp: '2026-12-20');
      await _bill(db, 'p2', item: 'i2', batch: 'T1', exp: '2026-12-01');
      await _bill(db, 'p3', item: 'i1', batch: 'S2', exp: '2027-09-01');

      final rows = await ExpiringStockLoader(db).load(
        businessId: _biz,
        warnDays: 30,
        today: DateTime(2026, 12, 7),
      );
      expect(rows.map((r) => '${r.itemName}/${r.batchNo}'), [
        'Tablet/T1',
        'Syrup/S1',
      ]);
      expect(rows.first.status, ExpiryStatus.expired);
      expect(rows.last.qty, 4);
    },
  );

  test('a deleted item still shows by placeholder, not a crash', () async {
    await _bill(db, 'p1', item: 'ghost', batch: 'G', exp: '2026-12-10');
    final rows = await ExpiringStockLoader(db).load(
      businessId: _biz,
      warnDays: 30,
      today: DateTime(2026, 12, 7),
    );
    expect(rows.single.itemName, 'Unknown item');
  });

  test('nothing expiring yields an empty list', () async {
    final rows = await ExpiringStockLoader(db).load(
      businessId: _biz,
      warnDays: 30,
      today: DateTime(2026, 12, 7),
    );
    expect(rows, isEmpty);
  });
}
