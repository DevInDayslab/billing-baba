import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/core/sync/models/sync_job.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:billing_baba/features/command_sync/application/document_row_backfill.dart';
import 'package:billing_baba/features/documents/data/local_document_number_service.dart';
import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';
import 'package:billing_baba/features/purchases/data/purchase_local_data_source.dart';
import 'package:billing_baba/features/sales/data/sales_invoice_command_repository.dart';
import 'package:billing_baba/features/sales/data/sales_local_data_source.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/models/sales_document_draft_input.dart';
import 'package:billing_baba/features/sales/sales_constants.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;
  late SyncQueue queue;
  late DocumentRowBackfill backfill;
  late SalesInvoiceCommandRepository salesRepo;

  const businessId = 'biz-backfill-1';

  setUpAll(() {
    LicenseMutationGate.instance.setLicensed(true);
  });

  tearDownAll(() {
    LicenseMutationGate.instance.setLicensed(false);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      StorageKeys.lastOpenedBusinessId: businessId,
    });
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(preferences: prefs);

    db = AppDatabase(NativeDatabase.memory());
    queue = SyncQueue(db);
    backfill = DocumentRowBackfill(
      salesLocal: SalesLocalDataSource(db),
      purchaseLocal: PurchaseLocalDataSource(db),
      syncQueue: queue,
    );
    salesRepo = SalesInvoiceCommandRepository(
      local: SalesLocalDataSource(db),
      syncQueue: queue,
      numbering: LocalDocumentNumberService(db),
      businessIdReader: () =>
          storage.read(StorageKeys.lastOpenedBusinessId) ?? '',
      deviceIdReader: () => 'device-backfill',
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('prepareForRowPush enqueues missing line rows', () async {
    final draft = await salesRepo.saveDraft(
      SalesDocumentDraftInput(
        documentType: SalesDocumentType.taxInvoice,
        documentSeries: SalesConstants.defaultDocumentSeries,
        partyId: 'party-1',
        documentDate: DateTime(2026, 11, 10),
        items: [
          const SaleLineItem(
            id: 'line-1',
            itemId: 'item-1',
            itemName: 'Widget',
            qty: 1,
            unit: 'Pcs',
            pricePerUnit: 100,
          ),
        ],
      ),
      itemNameToId: {'Widget': 'item-1'},
    );

    await salesRepo.finalize(documentId: draft.id);
    await queue.clearCompleted(businessId: businessId);

    await queue.enqueueCommand(
      businessId: businessId,
      command: 'finalize_sale',
      commandId: 'cmd-1',
      payload: {'document_id': draft.id},
      entityType: 'sales_documents',
      entityId: draft.id,
    );

    await backfill.prepareForRowPush(businessId);

    final pending = await queue.listPending(businessId: businessId);
    expect(
      pending.where((j) => j.entityType == 'sales_document_lines'),
      isNotEmpty,
    );
  });

  test('prepareForRowPush skips lines already on server (local syncVersion)', () async {
    final draft = await salesRepo.saveDraft(
      SalesDocumentDraftInput(
        documentType: SalesDocumentType.taxInvoice,
        documentSeries: SalesConstants.defaultDocumentSeries,
        partyId: 'party-1',
        documentDate: DateTime(2026, 11, 10),
        items: [
          const SaleLineItem(
            id: 'line-synced',
            itemId: 'item-1',
            itemName: 'Widget',
            qty: 1,
            unit: 'Pcs',
            pricePerUnit: 100,
          ),
        ],
      ),
      itemNameToId: {'Widget': 'item-1'},
    );

    await salesRepo.finalize(documentId: draft.id);
    await queue.clearCompleted(businessId: businessId);

    await (db.update(db.salesDocumentLinesLocal)
          ..where((t) => t.salesDocumentId.equals(draft.id)))
        .write(const SalesDocumentLinesLocalCompanion(syncVersion: Value(1)));

    await queue.enqueueCommand(
      businessId: businessId,
      command: 'finalize_sale',
      commandId: 'cmd-2',
      payload: {'document_id': draft.id},
      entityType: 'sales_documents',
      entityId: draft.id,
    );

    await backfill.prepareForRowPush(businessId);

    final pending = await queue.listPending(businessId: businessId);
    expect(
      pending.where((j) => j.entityType == 'sales_document_lines'),
      isEmpty,
    );
  });

  test('prepareForRowPush cancels lines for non-syncable parent (estimate)', () async {
    final draft = await salesRepo.saveDraft(
      SalesDocumentDraftInput(
        documentType: SalesDocumentType.estimate,
        documentSeries: SalesConstants.defaultDocumentSeries,
        partyId: 'party-1',
        documentDate: DateTime(2026, 11, 10),
        items: [
          const SaleLineItem(
            id: 'line-est',
            itemId: 'item-1',
            itemName: 'Widget',
            qty: 1,
            unit: 'Pcs',
            pricePerUnit: 50,
          ),
        ],
      ),
      itemNameToId: {'Widget': 'item-1'},
    );

    await queue.enqueueRowMutation(
      businessId: businessId,
      entityType: 'sales_document_lines',
      entityId: 'line-est-queue',
      operation: SyncQueueOperation.create,
      payload: {
        'sales_document_id': draft.id,
        'item_id': 'item-1',
        'quantity': '1',
        'unit': 'Pcs',
        'unit_price': '50',
        'line_total': '50',
        'sort_order': 0,
      },
    );

    await backfill.prepareForRowPush(businessId);

    final pending = await queue.listPending(businessId: businessId);
    expect(pending.where((j) => j.entityType == 'sales_document_lines'), isEmpty);
  });

  test('finalize command waits on in-flight line row jobs', () async {
    final command = SyncJob(
      id: 'job-cmd',
      mutationId: 'mut-cmd',
      kind: SyncQueueKind.command,
      entityType: 'sales_documents',
      entityId: 'doc-1',
      operation: SyncQueueOperation.command,
      payload: {'command': 'finalize_sale', 'document_id': 'doc-1'},
      businessId: businessId,
      status: SyncQueueStatus.pending,
      priority: SyncQueuePriority.high,
      createdAt: DateTime.now().toUtc(),
    );

    final lineJob = SyncJob(
      id: 'job-line',
      mutationId: 'mut-line',
      kind: SyncQueueKind.row,
      entityType: 'sales_document_lines',
      entityId: 'line-1',
      operation: SyncQueueOperation.create,
      payload: {'sales_document_id': 'doc-1'},
      businessId: businessId,
      status: SyncQueueStatus.pending,
      priority: SyncQueuePriority.high,
      createdAt: DateTime.now().toUtc(),
    );

    expect(
      DocumentRowBackfill.commandWaitingOnLines(
        command: command,
        inFlightLineRows: [lineJob],
      ),
      isTrue,
    );
  });
}
