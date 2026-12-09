import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/core/sync/models/sync_job.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:billing_baba/features/documents/data/local_document_number_service.dart';
import 'package:billing_baba/features/inventory/data/godown_local_source.dart';
import 'package:billing_baba/features/inventory/data/stock_batch_local_data_source.dart';
import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:billing_baba/features/purchases/data/purchase_local_data_source.dart';
import 'package:billing_baba/features/sales/data/sale_batch_allocator.dart';
import 'package:billing_baba/features/sales/data/sales_invoice_command_repository.dart';
import 'package:billing_baba/features/sales/data/sales_local_data_source.dart';
import 'package:billing_baba/features/sales/data/sales_return_command_repository.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/models/sales_document_draft_input.dart';
import 'package:billing_baba/features/sales/sales_constants.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const _biz = 'business-1';
final _now = DateTime.utc(2026, 12, 7);

class _Env {
  _Env(this.db, {required bool enabled}) {
    sales = SalesLocalDataSource(db);
    batches = StockBatchLocalDataSource(db);
    queue = SyncQueue(db);
    final allocator = SaleBatchAllocator(
      batches: batches,
      sales: sales,
      godowns: GodownLocalSource(db),
      enabled: () async => enabled,
    );
    invoices = SalesInvoiceCommandRepository(
      local: sales,
      syncQueue: queue,
      numbering: LocalDocumentNumberService(db),
      businessIdReader: () => _biz,
      deviceIdReader: () => 'device-1',
      batchAllocator: allocator,
    );
    returns = SalesReturnCommandRepository(
      local: sales,
      syncQueue: queue,
      numbering: LocalDocumentNumberService(db),
      businessIdReader: () => _biz,
      deviceIdReader: () => 'device-1',
      batchAllocator: allocator,
    );
  }

  final AppDatabase db;
  late final SalesLocalDataSource sales;
  late final StockBatchLocalDataSource batches;
  late final SyncQueue queue;
  late final SalesInvoiceCommandRepository invoices;
  late final SalesReturnCommandRepository returns;

  Future<void> seed() async {
    await db.into(db.godownsLocal).insert(
      GodownsLocalCompanion.insert(
        id: 'g1',
        businessId: _biz,
        name: 'Main',
        isDefault: const Value(true),
        createdAt: _now,
        updatedAt: _now,
      ),
    );
    final purchases = PurchaseLocalDataSource(db);
    for (final p in [('pa', 'A', '2027-01-31', '5'), ('pb', 'B', '2027-06-30', '10')]) {
      await purchases.upsertDocument(
        id: p.$1,
        businessId: _biz,
        documentType: 'purchase_bill',
        status: 'finalized',
        documentSeries: 'PB',
        partyId: 'party',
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
      await purchases.replaceLines(
        businessId: _biz,
        purchaseDocumentId: p.$1,
        lines: [
          PurchaseDocumentLineLocalData(
            id: '${p.$1}-l',
            businessId: _biz,
            purchaseDocumentId: p.$1,
            itemId: 'item-1',
            quantity: p.$4,
            unit: 'PCS',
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
            batchNo: p.$2,
            expDate: p.$3,
            sortOrder: 0,
            syncVersion: 0,
            isDeleted: false,
            createdAt: _now,
            updatedAt: _now,
          ),
        ],
      );
    }
  }

  Future<String> sell(double qty, {String batchNo = '', int n = 1}) async {
    final draft = await invoices.saveDraft(
      SalesDocumentDraftInput(
        documentType: SalesDocumentType.taxInvoice,
        documentSeries: SalesConstants.defaultDocumentSeries,
        partyId: 'party-1',
        items: [
          SaleLineItem(
            id: 'line-$n',
            itemId: 'item-1',
            itemName: 'Widget',
            qty: qty,
            unit: 'PCS',
            pricePerUnit: 5,
            batchNo: batchNo,
          ),
        ],
      ),
      itemNameToId: const {'Widget': 'item-1'},
    );
    await invoices.finalize(documentId: draft.id, godownId: 'g1');
    return draft.id;
  }

  Future<List<BatchAllocation>> allocationsOf(String docId) async {
    final doc = await sales.getDocument(docId);
    return BatchAllocation.listFromJson(doc!.lines.single.batchAllocations);
  }

  Future<double> remaining(String batch) async {
    final all = await batches.loadBatches(businessId: _biz);
    return all
        .where((b) => b.identity.batchNo == batch)
        .fold<double>(0, (s, b) => s + b.qtyRemaining);
  }
}

Future<_Env> _env({bool enabled = true}) async {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  final env = _Env(db, enabled: enabled);
  await env.seed();
  return env;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('finalize allocates FEFO across batches and drains them', () async {
    final env = await _env();
    final id = await env.sell(8);
    final alloc = await env.allocationsOf(id);
    expect(alloc.map((a) => '${a.batchNo}:${a.qty}'), ['A:5.0', 'B:3.0']);
    expect(await env.remaining('A'), 0);
    expect(await env.remaining('B'), 7);
  });

  test('a batch named on the line is used first', () async {
    final env = await _env();
    final id = await env.sell(8, batchNo: 'B');
    expect((await env.allocationsOf(id)).single.batchNo, 'B');
    expect(await env.remaining('A'), 5);
    expect(await env.remaining('B'), 2);
  });

  test('selling more than the batches hold does not throw', () async {
    final env = await _env();
    final id = await env.sell(20);
    final total = (await env.allocationsOf(id)).fold<double>(0, (s, a) => s + a.qty);
    expect(total, 15);
    expect(await env.remaining('A'), 0);
    expect(await env.remaining('B'), 0);
  });

  test('re-finalizing the same document does not consume twice', () async {
    final env = await _env();
    final id = await env.sell(8);
    await env.invoices.finalize(documentId: id, godownId: 'g1');
    expect(await env.remaining('B'), 7);
    expect((await env.allocationsOf(id)).map((a) => a.qty), [5, 3]);
  });

  test('tracking off leaves lines without allocations', () async {
    final env = await _env(enabled: false);
    final id = await env.sell(8);
    expect(await env.allocationsOf(id), isEmpty);
    expect(await env.remaining('A'), 5);
  });

  test('changed allocations are queued for sync', () async {
    final env = await _env();
    final id = await env.sell(8);
    final jobs = await env.queue.listPending();
    final lineJobs = jobs.where(
      (j) =>
          j.kind == SyncQueueKind.row &&
          j.entityType == 'sales_document_lines' &&
          j.payload.containsKey('batch_allocations'),
    );
    expect(lineJobs, isNotEmpty);
    expect(lineJobs.last.payload['batch_allocations'], isA<String>());
    expect(id, isNotEmpty);
  });

  test('a sales return restores the sold batches', () async {
    final env = await _env();
    final invoiceId = await env.sell(8);
    final draft = await env.returns.saveDraft(
      SalesDocumentDraftInput(
        documentType: SalesDocumentType.salesReturn,
        documentSeries: SalesConstants.creditNoteSeries,
        partyId: 'party-1',
        convertedFromId: invoiceId,
        items: const [
          SaleLineItem(
            id: 'ret-1',
            itemId: 'item-1',
            itemName: 'Widget',
            qty: 6,
            unit: 'PCS',
            pricePerUnit: 5,
          ),
        ],
      ),
      itemNameToId: const {'Widget': 'item-1'},
    );
    await env.returns.finalize(documentId: draft.id, godownId: 'g1');
    // 8 sold = A5 + B3; returning 6 replays A5 then B1.
    expect(await env.remaining('A'), 5);
    expect(await env.remaining('B'), 8);
  });
}
