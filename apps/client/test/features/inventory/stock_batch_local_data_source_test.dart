import 'dart:convert';

import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/features/inventory/data/stock_batch_local_data_source.dart';
import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:billing_baba/features/purchases/data/purchase_local_data_source.dart';
import 'package:billing_baba/features/sales/data/sales_local_data_source.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const _biz = 'b1';
final _now = DateTime.utc(2026, 12, 7);

late AppDatabase db;
late PurchaseLocalDataSource purchases;
late SalesLocalDataSource sales;
late StockBatchLocalDataSource batches;

Future<void> _godowns() async {
  for (final g in [('g1', true), ('g2', false)]) {
    await db
        .into(db.godownsLocal)
        .insert(
          GodownsLocalCompanion.insert(
            id: g.$1,
            businessId: _biz,
            name: g.$1,
            isDefault: Value(g.$2),
            createdAt: _now,
            updatedAt: _now,
          ),
        );
  }
}

Future<void> _purchase(
  String id, {
  required String type,
  String status = 'finalized',
  String? godown = 'g1',
  required String qty,
  String? batch,
  String? exp,
  String item = 'i1',
}) async {
  await purchases.upsertDocument(
    id: id,
    businessId: _biz,
    documentType: type,
    status: status,
    documentSeries: 'S',
    partyId: 'p',
    isGstFormal: false,
    subtotal: '0',
    discountTotal: '0',
    taxAmount: '0',
    totalAmount: '0',
    documentDate: '2026-12-07',
    godownId: godown,
    syncVersion: 0,
    createdAt: _now,
    updatedAt: _now,
  );
  await purchases.replaceLines(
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

Future<void> _sale(
  String id, {
  String type = 'tax_invoice',
  String status = 'finalized',
  String? godown = 'g1',
  required String qty,
  List<BatchAllocation>? alloc,
  String item = 'i1',
}) async {
  await sales.upsertDocument(
    id: id,
    businessId: _biz,
    documentType: type,
    status: status,
    documentSeries: 'S',
    partyId: 'p',
    isGstFormal: false,
    subtotal: '0',
    discountTotal: '0',
    taxAmount: '0',
    totalAmount: '0',
    documentDate: '2026-12-07',
    godownId: godown,
    syncVersion: 0,
    createdAt: _now,
    updatedAt: _now,
  );
  await sales.replaceLines(
    businessId: _biz,
    salesDocumentId: id,
    lines: [
      SalesDocumentLineLocalData(
        id: '$id-l',
        businessId: _biz,
        salesDocumentId: id,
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
        batchAllocations: alloc == null
            ? null
            : BatchAllocation.listToJson(alloc),
        sortOrder: 0,
        syncVersion: 0,
        isDeleted: false,
        createdAt: _now,
        updatedAt: _now,
      ),
    ],
  );
}

Future<double> _remaining({String batch = 'A', String godown = 'g1'}) async {
  final all = await batches.loadBatches(businessId: _biz);
  final match = all.where(
    (b) => b.identity.batchNo == batch && b.identity.godownId == godown,
  );
  return match.fold<double>(0, (s, b) => s + b.qtyRemaining);
}

void main() {
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    purchases = PurchaseLocalDataSource(db);
    sales = SalesLocalDataSource(db);
    batches = StockBatchLocalDataSource(db);
    await _godowns();
  });
  tearDown(() => db.close());

  test('purchase minus sale allocation leaves the remainder', () async {
    await _purchase(
      'p1',
      type: 'purchase_bill',
      qty: '10',
      batch: 'A',
      exp: '2027-01-31',
    );
    await _sale(
      's1',
      qty: '4',
      alloc: [
        BatchAllocation(batchNo: 'A', qty: 4, expDate: DateTime(2027, 1, 31)),
      ],
    );
    expect(await _remaining(), 6);
    final b = (await batches.loadBatches(businessId: _biz)).single;
    expect(b.identity.expDate, DateTime(2027, 1, 31));
  });

  test('draft or deleted sale no longer consumes the batch', () async {
    await _purchase(
      'p1',
      type: 'purchase_bill',
      qty: '10',
      batch: 'A',
      exp: '2027-01-31',
    );
    final alloc = [
      BatchAllocation(batchNo: 'A', qty: 4, expDate: DateTime(2027, 1, 31)),
    ];
    await _sale('s1', qty: '4', alloc: alloc);
    expect(await _remaining(), 6);

    await _sale('s1', qty: '4', alloc: alloc, status: 'draft');
    expect(await _remaining(), 10);

    await _sale('s1', qty: '4', alloc: alloc);
    expect(await _remaining(), 6);
    await (db.update(db.salesDocumentsLocal)..where((t) => t.id.equals('s1')))
        .write(const SalesDocumentsLocalCompanion(isDeleted: Value(true)));
    expect(await _remaining(), 10);
  });

  test('sales return restores and purchase return deducts', () async {
    await _purchase(
      'p1',
      type: 'purchase_bill',
      qty: '10',
      batch: 'A',
      exp: '2027-01-31',
    );
    final a2 = [
      BatchAllocation(batchNo: 'A', qty: 2, expDate: DateTime(2027, 1, 31)),
    ];
    await _sale(
      's1',
      qty: '4',
      alloc: [
        BatchAllocation(batchNo: 'A', qty: 4, expDate: DateTime(2027, 1, 31)),
      ],
    );
    await _sale('r1', type: 'sales_return', qty: '2', alloc: a2);
    expect(await _remaining(), 8);
    await _purchase(
      'pr1',
      type: 'purchase_return',
      qty: '3',
      batch: 'A',
      exp: '2027-01-31',
    );
    expect(await _remaining(), 5);
  });

  test('draft purchases and lines without batch data are ignored', () async {
    await _purchase(
      'p1',
      type: 'purchase_bill',
      status: 'draft',
      qty: '10',
      batch: 'A',
      exp: '2027-01-31',
    );
    await _purchase('p2', type: 'purchase_bill', qty: '10');
    await _sale('s1', qty: '4');
    expect(await batches.loadBatches(businessId: _biz), isEmpty);
  });

  test('same batch number in two godowns stays separate', () async {
    await _purchase(
      'p1',
      type: 'purchase_bill',
      qty: '3',
      batch: 'A',
      exp: '2027-01-31',
      godown: 'g1',
    );
    await _purchase(
      'p2',
      type: 'purchase_bill',
      qty: '7',
      batch: 'A',
      exp: '2027-01-31',
      godown: 'g2',
    );
    expect(await _remaining(godown: 'g1'), 3);
    expect(await _remaining(godown: 'g2'), 7);
    final g2Only = await batches.loadBatches(businessId: _biz, godownId: 'g2');
    expect(g2Only.single.qtyRemaining, 7);
  });

  test('missing document godown falls back to the default godown', () async {
    await _purchase(
      'p1',
      type: 'purchase_bill',
      qty: '5',
      batch: 'A',
      exp: '2027-01-31',
      godown: null,
    );
    expect(await _remaining(godown: 'g1'), 5);
  });

  test('opening batches on the item count once', () async {
    await db
        .into(db.itemsLocal)
        .insert(
          ItemsLocalCompanion.insert(
            id: 'i9',
            businessId: _biz,
            name: 'Opening',
            customFields: Value(
              jsonEncode({
                '_bb_inventory_tracking_mode': 'batch',
                '_bb_opening_stock_batches': jsonEncode([
                  {
                    'id': 'x',
                    'batch_no': 'A',
                    'exp_date': '2027-02-28',
                    'opening_qty': '12',
                  },
                  {'id': 'y', 'batch_no': 'Z', 'opening_qty': '0'},
                ]),
              }),
            ),
            createdAt: _now,
            updatedAt: _now,
          ),
        );
    final all = await batches.loadBatches(businessId: _biz, itemId: 'i9');
    expect(all, hasLength(1));
    expect(all.single.qtyRemaining, 12);
    expect(all.single.identity.godownId, 'g1');
  });

  test('item filter limits the result', () async {
    await _purchase(
      'p1',
      type: 'purchase_bill',
      qty: '3',
      batch: 'A',
      exp: '2027-01-31',
      item: 'i1',
    );
    await _purchase(
      'p2',
      type: 'purchase_bill',
      qty: '4',
      batch: 'B',
      exp: '2027-01-31',
      item: 'i2',
    );
    final only = await batches.loadBatches(businessId: _biz, itemId: 'i2');
    expect(only.single.identity.batchNo, 'B');
  });
}
