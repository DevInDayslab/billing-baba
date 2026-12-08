import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/core/sync/models/sync_job.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:billing_baba/features/documents/data/local_document_number_service.dart';
import 'package:billing_baba/features/inventory/data/godown_local_source.dart';
import 'package:billing_baba/features/inventory/data/expiring_stock_loader.dart';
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
    await db
        .into(db.godownsLocal)
        .insert(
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
    for (final p in [
      ('pa', 'A', '2026-12-20', '5'),
      ('pb', 'B', '2027-06-30', '10'),
    ]) {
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

  Future<List<String>> expiring() async {
    final rows = await ExpiringStockLoader(db).load(
      businessId: _biz,
      warnDays: 30,
      today: DateTime(2026, 12, 7),
    );
    return [for (final r in rows) '${r.batchNo}:${r.qty}'];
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

  test(
    'purchase -> sale -> delete keeps the Expiring Soon rows honest',
    () async {
      final env = await _env();
      // Only batch A (exp 20 Dec) is inside the 30-day window.
      expect(await env.expiring(), ['A:5.0']);

      final id = await env.sell(2);
      expect(await env.expiring(), ['A:3.0']);

      // Deleting the sale puts the stock back.
      await env.sales.softDeleteDocument(id, _now);
      expect(await env.expiring(), ['A:5.0']);
    },
  );

  test('selling a batch out removes it from the list', () async {
    final env = await _env();
    await env.sell(5);
    expect(await env.expiring(), isEmpty);
    // The later batch is untouched and still tracked.
    expect(await env.remaining('B'), 10);
  });

  test('turning tracking off keeps the data, nothing is lost', () async {
    final env = await _env(enabled: false);
    // Allocation is skipped while off, but receipts are still recorded.
    await env.sell(2);
    expect(await env.remaining('A'), 5);
    expect(await env.expiring(), ['A:5.0']);
  });
}
