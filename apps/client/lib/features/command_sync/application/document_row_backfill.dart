import 'dart:convert';

import 'package:billing_baba/core/sync/models/sync_job.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:billing_baba/features/inventory/data/item_local_source.dart';
import 'package:billing_baba/features/purchases/data/purchase_document_payload_builder.dart';
import 'package:billing_baba/features/purchases/data/purchase_local_data_source.dart';
import 'package:billing_baba/features/purchases/models/dto/purchase_document_dto.dart';
import 'package:billing_baba/features/sales/data/sales_document_payload_builder.dart';
import 'package:billing_baba/features/sales/data/sales_local_data_source.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';

const _finalizeCommands = {
  'finalize_sale',
  'finalize_purchase',
  'finalize_credit_note',
  'finalize_debit_note',
};

const _salesLineEntity = 'sales_document_lines';
const _purchaseLineEntity = 'purchase_document_lines';

/// Row-syncable types (must match API `guardDraftDocumentRow` in row-entities).
const _syncableSalesDocumentTypes = {'tax_invoice', 'sales_return', 'pos'};
const _syncablePurchaseDocumentTypes = {
  'purchase_bill',
  'purchase_return',
};

/// Ensures document **lines** exist in the sync queue before finalize commands.
class DocumentRowBackfill {
  DocumentRowBackfill({
    required SalesLocalDataSource salesLocal,
    required PurchaseLocalDataSource purchaseLocal,
    required SyncQueue syncQueue,
    ItemLocalSource? itemLocal,
    String? Function()? deviceIdReader,
  }) : _salesLocal = salesLocal,
       _purchaseLocal = purchaseLocal,
       _syncQueue = syncQueue,
       _itemLocal = itemLocal,
       _deviceIdReader = deviceIdReader;

  final SalesLocalDataSource _salesLocal;
  final PurchaseLocalDataSource _purchaseLocal;
  final SyncQueue _syncQueue;
  final ItemLocalSource? _itemLocal;
  final String? Function()? _deviceIdReader;

  /// Call from row sync **before** push so lines upload in the same pass.
  Future<void> prepareForRowPush(String businessId) async {
    await _syncQueue.requeueFailedDocumentLineRows(businessId: businessId);
    await _syncQueue.remediatePendingDuplicateUnitCreates(businessId: businessId);
    await _syncQueue.remediateDuplicateRowJobsByEntity(businessId: businessId);
    await cancelStaleDocumentRowJobs(businessId);
    await cancelInvalidLineRowJobs(businessId);
    await cancelUnsupportedLineRowJobs(businessId);
    await cancelUnsupportedFinalizeCommands(businessId);
    await cancelRedundantHeaderUpdates(businessId);
    await ensureItemsForPendingLineRows(businessId);
    await ensureHeadersForPendingLineRows(businessId);
    final pending = await _syncQueue.listPending(businessId: businessId);
    final commandJobs = pending
        .where((j) => j.kind == SyncQueueKind.command)
        .toList();
    if (commandJobs.isEmpty) return;
    await _enqueueMissingLines(
      businessId: businessId,
      commandJobs: commandJobs,
    );
  }

  /// Enqueues a draft header when lines need a parent on the server.
  Future<void> ensureHeaderForDocument({
    required String businessId,
    required String documentId,
    required bool isSales,
  }) async {
    if (isSales) {
      final doc = await _salesLocal.getDocument(documentId);
      if (doc == null) return;
      if (!_syncableSalesDocumentTypes.contains(doc.documentType)) return;
      await _enqueueSalesHeaderCreate(businessId, doc);
      return;
    }
    final doc = await _purchaseLocal.getDocument(documentId);
    if (doc == null) return;
    if (!_syncablePurchaseDocumentTypes.contains(doc.documentType)) return;
    await _enqueuePurchaseHeaderCreate(businessId, doc);
  }

  Future<void> cancelInvalidLineRowJobs(String businessId) async {
    final pending = await _syncQueue.listPending(businessId: businessId);
    for (final job in pending) {
      if (job.kind != SyncQueueKind.row) continue;
      if (job.entityType != _salesLineEntity &&
          job.entityType != _purchaseLineEntity) {
        continue;
      }
      if (job.operation != SyncQueueOperation.delete) continue;
      final domain = SyncJob.domainOnly(job.payload);
      final parent = job.entityType == _salesLineEntity
          ? domain['sales_document_id']
          : domain['purchase_document_id'];
      if (domain.isEmpty ||
          parent == null ||
          SyncJob.readBaseSyncVersion(job.payload) == 0) {
        await _syncQueue.cancel(job.id);
      }
    }
  }

  Future<void> ensureItemsForPendingLineRows(String businessId) async {
    final itemLocal = _itemLocal;
    if (itemLocal == null) return;

    final pending = await _syncQueue.listPending(businessId: businessId);
    final itemIds = <String>{};
    for (final job in pending) {
      if (job.kind != SyncQueueKind.row) continue;
      if (job.entityType != _salesLineEntity &&
          job.entityType != _purchaseLineEntity) {
        continue;
      }
      final domain = SyncJob.domainOnly(job.payload);
      final itemId = domain['item_id']?.toString();
      if (itemId != null && itemId.isNotEmpty) itemIds.add(itemId);
    }

    for (final itemId in itemIds) {
      await _enqueueItemCreateIfNeeded(businessId, itemId);
    }
  }

  Future<void> _enqueueItemCreateIfNeeded(
    String businessId,
    String itemId,
  ) async {
    final itemLocal = _itemLocal;
    if (itemLocal == null) return;

    final row = await itemLocal.getById(itemId);
    if (row == null || row.isDeleted) return;
    if (row.syncVersion > 0) return;
    if (await _hasInFlightRowJob(itemId, 'items')) return;

    final now = DateTime.now().toUtc();
    Map<String, dynamic>? customFields;
    if (row.customFields != null && row.customFields!.isNotEmpty) {
      try {
        customFields = jsonDecode(row.customFields!) as Map<String, dynamic>;
      } on Object {
        customFields = null;
      }
    }

    await _syncQueue.enqueueRowMutation(
      businessId: businessId,
      entityType: 'items',
      entityId: itemId,
      operation: SyncQueueOperation.create,
      payload: {
        'name': row.name,
        'short_name': row.shortName,
        'alias': row.alias,
        'search_keywords': row.searchKeywords,
        'description': row.description,
        'item_type': row.itemType,
        'has_stock_tracking': row.hasStockTracking,
        'category_id': row.categoryId,
        'brand_id': row.brandId,
        'hsn_code': row.hsnCode,
        'barcode': row.barcode,
        'base_unit': row.baseUnit,
        'mrp': row.mrp,
        'is_mrp_only': row.isMrpOnly,
        'market_price': row.marketPrice,
        'sale_price': row.salePrice,
        'purchase_price': row.purchasePrice,
        'reorder_level': row.reorderLevel,
        'default_tax_rate': row.defaultTaxRate,
        'primary_image_url': row.primaryImageUrl,
        if (customFields != null) 'custom_fields': customFields,
      },
      deviceId: _deviceIdReader?.call(),
      priority: SyncQueuePriority.high,
      clientUpdatedAt: now,
    );
  }

  /// Drops finalize commands for documents that cannot be row-synced or are missing locally.
  Future<void> cancelUnsupportedFinalizeCommands(String businessId) async {
    final pending = await _syncQueue.listPending(businessId: businessId);
    for (final job in pending) {
      if (job.kind != SyncQueueKind.command) continue;
      final command = job.payload['command']?.toString() ?? '';
      if (!_finalizeCommands.contains(command)) continue;

      final documentId =
          job.payload['document_id']?.toString() ??
          job.entityId ??
          job.payload['documentId']?.toString();
      if (documentId == null || documentId.isEmpty) {
        await _syncQueue.cancel(job.id);
        continue;
      }

      final isSales =
          command == 'finalize_sale' || command == 'finalize_credit_note';
      if (isSales) {
        final doc = await _salesLocal.getDocument(documentId);
        if (doc == null ||
            !_syncableSalesDocumentTypes.contains(doc.documentType)) {
          await _syncQueue.cancel(job.id);
        }
      } else {
        final doc = await _purchaseLocal.getDocument(documentId);
        if (doc == null ||
            !_syncablePurchaseDocumentTypes.contains(doc.documentType)) {
          await _syncQueue.cancel(job.id);
        }
      }
    }
  }

  Future<void> cancelUnsupportedLineRowJobs(String businessId) async {
    final pending = await _syncQueue.listPending(businessId: businessId);
    for (final job in pending) {
      if (job.kind != SyncQueueKind.row) continue;

      if (job.entityType == _salesLineEntity) {
        final parent = _readParentId(job, 'sales_document_id');
        if (parent == null) continue;
        final doc = await _salesLocal.getDocument(parent);
        if (doc == null ||
            !_syncableSalesDocumentTypes.contains(doc.documentType)) {
          await _syncQueue.cancel(job.id);
        }
        continue;
      }

      if (job.entityType == _purchaseLineEntity) {
        final parent = _readParentId(job, 'purchase_document_id');
        if (parent == null) continue;
        final doc = await _purchaseLocal.getDocument(parent);
        if (doc == null ||
            !_syncablePurchaseDocumentTypes.contains(doc.documentType)) {
          await _syncQueue.cancel(job.id);
        }
      }
    }
  }

  /// Ensures draft headers exist in the queue before line rows reference them.
  Future<void> ensureHeadersForPendingLineRows(String businessId) async {
    final pending = await _syncQueue.listPending(businessId: businessId);
    final salesParents = <String>{};
    final purchaseParents = <String>{};

    for (final job in pending) {
      if (job.kind != SyncQueueKind.row) continue;
      if (job.entityType == _salesLineEntity) {
        final parent = _readParentId(job, 'sales_document_id');
        if (parent != null) salesParents.add(parent);
      }
      if (job.entityType == _purchaseLineEntity) {
        final parent = _readParentId(job, 'purchase_document_id');
        if (parent != null) purchaseParents.add(parent);
      }
    }

    for (final documentId in salesParents) {
      final doc = await _salesLocal.getDocument(documentId);
      if (doc == null) continue;
      if (!_syncableSalesDocumentTypes.contains(doc.documentType)) continue;
      final headerSync = await _salesLocal.getHeaderSyncVersion(documentId) ?? 0;
      if (headerSync == 0) {
        await _enqueueSalesHeaderCreate(businessId, doc);
      }
    }

    for (final documentId in purchaseParents) {
      final doc = await _purchaseLocal.getDocument(documentId);
      if (doc == null) continue;
      if (!_syncablePurchaseDocumentTypes.contains(doc.documentType)) continue;
      final headerSync =
          await _purchaseLocal.getHeaderSyncVersion(documentId) ?? 0;
      if (headerSync == 0) {
        await _enqueuePurchaseHeaderCreate(businessId, doc);
      }
    }
  }

  static String? _readParentId(SyncJob job, String key) {
    final domain = SyncJob.domainOnly(job.payload);
    final fromDomain = domain[key]?.toString();
    if (fromDomain != null && fromDomain.isNotEmpty) return fromDomain;
    final fromPayload = job.payload[key]?.toString();
    if (fromPayload != null && fromPayload.isNotEmpty) return fromPayload;
    return null;
  }

  Future<void> backfillForDocumentId({
    required String businessId,
    required String documentId,
    required bool isSales,
  }) async {
    if (isSales) {
      final doc = await _salesLocal.getDocument(documentId);
      if (doc == null || doc.lines.isEmpty) return;
      if (!_syncableSalesDocumentTypes.contains(doc.documentType)) return;
      await _enqueueSalesLines(businessId, documentId, doc.lines);
      return;
    }
    final doc = await _purchaseLocal.getDocument(documentId);
    if (doc == null || doc.lines.isEmpty) return;
    if (!_syncablePurchaseDocumentTypes.contains(doc.documentType)) return;
    await _enqueuePurchaseLines(businessId, documentId, doc.lines);
  }

  /// Drops pending header/line row jobs after a document is finalized on the server.
  Future<void> cancelPendingRowsForFinalizedDocument({
    required String businessId,
    required String documentId,
    required bool isSales,
  }) async {
    final pending = await _syncQueue.listPending(businessId: businessId);
    final lineEntity = isSales ? _salesLineEntity : _purchaseLineEntity;
    final headerEntity = isSales ? 'sales_documents' : 'purchase_documents';
    final parentKey = isSales ? 'sales_document_id' : 'purchase_document_id';

    for (final job in pending) {
      if (job.kind != SyncQueueKind.row) continue;
      if (job.entityType == headerEntity && job.entityId == documentId) {
        await _syncQueue.cancel(job.id);
        continue;
      }
      if (job.entityType == lineEntity) {
        final domain = SyncJob.domainOnly(job.payload);
        final parent = domain[parentKey]?.toString() ?? job.payload[parentKey];
        if (parent == documentId) {
          await _syncQueue.cancel(job.id);
        }
      }
    }
  }

  /// Cancels queued rows that are already on the server or cannot be row-synced.
  Future<void> cancelStaleDocumentRowJobs(String businessId) async {
    final pending = await _syncQueue.listPending(businessId: businessId);
    for (final job in pending) {
      if (job.kind != SyncQueueKind.row) continue;

      final lineId = job.entityId;
      if (job.entityType == _salesLineEntity && lineId != null) {
        final version = await _salesLocal.getLineSyncVersion(lineId);
        if ((version ?? 0) > 0) {
          await _syncQueue.cancel(job.id);
        }
        continue;
      }
      if (job.entityType == _purchaseLineEntity && lineId != null) {
        final version = await _purchaseLocal.getLineSyncVersion(lineId);
        if ((version ?? 0) > 0) {
          await _syncQueue.cancel(job.id);
        }
        continue;
      }

      if (job.entityType == 'sales_documents' && lineId != null) {
        final doc = await _salesLocal.getDocument(lineId);
        if (doc == null) continue;
        if (!_syncableSalesDocumentTypes.contains(doc.documentType) &&
            job.operation == SyncQueueOperation.create) {
          await _syncQueue.cancel(job.id);
          continue;
        }
        if (doc.status == 'finalized') {
          await _cancelInFlightLinesForDocument(
            pending: pending,
            documentId: lineId,
            lineEntity: _salesLineEntity,
            parentKey: 'sales_document_id',
          );
        }
        continue;
      }

      if (job.entityType == 'purchase_documents' && lineId != null) {
        final doc = await _purchaseLocal.getDocument(lineId);
        if (doc == null) continue;
        if (!_syncablePurchaseDocumentTypes.contains(doc.documentType) &&
            job.operation == SyncQueueOperation.create) {
          await _syncQueue.cancel(job.id);
          continue;
        }
        if (doc.status == 'finalized') {
          await _cancelInFlightLinesForDocument(
            pending: pending,
            documentId: lineId,
            lineEntity: _purchaseLineEntity,
            parentKey: 'purchase_document_id',
          );
        }
      }
    }
  }

  Future<void> _cancelInFlightLinesForDocument({
    required List<SyncJob> pending,
    required String documentId,
    required String lineEntity,
    required String parentKey,
  }) async {
    for (final job in pending) {
      if (job.kind != SyncQueueKind.row || job.entityType != lineEntity) {
        continue;
      }
      final domain = SyncJob.domainOnly(job.payload);
      final parent = domain[parentKey]?.toString() ?? job.payload[parentKey];
      if (parent == documentId) {
        await _syncQueue.cancel(job.id);
      }
    }
  }

  /// True when in-flight line row jobs still reference [documentId].
  static bool commandWaitingOnLines({
    required SyncJob command,
    required List<SyncJob> inFlightLineRows,
  }) {
    final commandName = command.payload['command']?.toString() ?? '';
    if (!_finalizeCommands.contains(commandName)) return false;

    final documentId =
        command.payload['document_id']?.toString() ??
        command.entityId ??
        command.payload['documentId']?.toString();
    if (documentId == null || documentId.isEmpty) return false;

    final isSales =
        commandName == 'finalize_sale' || commandName == 'finalize_credit_note';
    final lineEntity = isSales ? _salesLineEntity : _purchaseLineEntity;
    final parentKey = isSales ? 'sales_document_id' : 'purchase_document_id';

    for (final row in inFlightLineRows) {
      if (row.entityType != lineEntity) continue;
      if (!_isInFlight(row)) continue;
      final domain = SyncJob.domainOnly(row.payload);
      final parent = domain[parentKey]?.toString() ?? row.payload[parentKey];
      if (parent == documentId) return true;
    }
    return false;
  }

  Future<void> cancelRedundantHeaderUpdates(String businessId) async {
    final pending = await _syncQueue.listPending(businessId: businessId);
    final finalizeDocIds = <String>{
      for (final job in pending)
        if (job.kind == SyncQueueKind.command &&
            _finalizeCommands.contains(job.payload['command']))
          job.payload['document_id']?.toString() ?? job.entityId ?? '',
    }..removeWhere((id) => id.isEmpty);

    if (finalizeDocIds.isEmpty) return;

    for (final job in pending) {
      if (job.kind != SyncQueueKind.row) continue;
      if (job.operation != SyncQueueOperation.update) continue;
      if (job.entityType != 'sales_documents' &&
          job.entityType != 'purchase_documents') {
        continue;
      }
      final id = job.entityId;
      if (id == null || !finalizeDocIds.contains(id)) continue;

      final syncVersion = job.entityType == 'sales_documents'
          ? await _salesLocal.getHeaderSyncVersion(id)
          : await _purchaseLocal.getHeaderSyncVersion(id);
      if ((syncVersion ?? 0) > 0) {
        await _syncQueue.cancel(job.id);
      }
    }
  }

  Future<void> _enqueueMissingLines({
    required String businessId,
    required List<SyncJob> commandJobs,
  }) async {
    for (final job in commandJobs) {
      final command = job.payload['command']?.toString() ?? '';
      if (!_finalizeCommands.contains(command)) continue;
      final documentId =
          job.payload['document_id']?.toString() ??
          job.entityId ??
          job.payload['documentId']?.toString();
      if (documentId == null || documentId.isEmpty) continue;

      if (command == 'finalize_sale' || command == 'finalize_credit_note') {
        final doc = await _salesLocal.getDocument(documentId);
        if (doc == null || doc.lines.isEmpty) continue;
        if (!_syncableSalesDocumentTypes.contains(doc.documentType)) continue;
        final headerSync =
            await _salesLocal.getHeaderSyncVersion(documentId) ?? 0;
        if (headerSync == 0) {
          await _enqueueSalesHeaderCreate(businessId, doc);
        }
        await _enqueueSalesLines(businessId, documentId, doc.lines);
      } else {
        final doc = await _purchaseLocal.getDocument(documentId);
        if (doc == null || doc.lines.isEmpty) continue;
        if (!_syncablePurchaseDocumentTypes.contains(doc.documentType)) {
          continue;
        }
        final headerSync =
            await _purchaseLocal.getHeaderSyncVersion(documentId) ?? 0;
        if (headerSync == 0) {
          await _enqueuePurchaseHeaderCreate(businessId, doc);
        }
        await _enqueuePurchaseLines(businessId, documentId, doc.lines);
      }
    }
  }

  Future<void> _enqueueSalesHeaderCreate(
    String businessId,
    SalesDocumentDto document,
  ) async {
    if (await _hasInFlightRowJob(document.id, 'sales_documents')) return;

    final now = DateTime.now().toUtc();
    await _syncQueue.enqueueRowMutation(
      businessId: businessId,
      entityType: 'sales_documents',
      entityId: document.id,
      operation: SyncQueueOperation.create,
      payload: buildSalesDocumentRowPayload(
        documentType: document.documentType,
        documentSeries: document.documentSeries,
        partyId: document.partyId,
        isGstFormal: document.isGstFormal,
        documentNumber: document.documentNumber,
        documentDate: document.documentDate,
        convertedFromId: document.convertedFromId,
        notes: document.notes,
        subtotal: document.subtotal,
        discountTotal: document.discountTotal,
        taxAmount: document.taxAmount,
        totalAmount: document.totalAmount,
      ),
      deviceId: _deviceIdReader?.call(),
      priority: SyncQueuePriority.high,
      clientUpdatedAt: now,
    );
  }

  Future<void> _enqueuePurchaseHeaderCreate(
    String businessId,
    PurchaseDocumentDto document,
  ) async {
    if (await _hasInFlightRowJob(document.id, 'purchase_documents')) return;

    final now = DateTime.now().toUtc();
    await _syncQueue.enqueueRowMutation(
      businessId: businessId,
      entityType: 'purchase_documents',
      entityId: document.id,
      operation: SyncQueueOperation.create,
      payload: buildPurchaseDocumentRowPayload(
        documentType: document.documentType,
        documentSeries: document.documentSeries,
        partyId: document.partyId,
        isGstFormal: document.isGstFormal,
        documentNumber: document.documentNumber,
        documentDate: document.documentDate,
        convertedFromId: document.convertedFromId,
        supplierInvoiceNumber: document.supplierInvoiceNumber,
        dueDate: document.dueDate,
        notes: document.notes,
        subtotal: document.subtotal,
        discountTotal: document.discountTotal,
        taxAmount: document.taxAmount,
        totalAmount: document.totalAmount,
      ),
      deviceId: _deviceIdReader?.call(),
      priority: SyncQueuePriority.high,
      clientUpdatedAt: now,
    );
  }

  Future<void> _enqueueSalesLines(
    String businessId,
    String documentId,
    List<SalesDocumentLineDto> lines,
  ) async {
    final now = DateTime.now().toUtc();
    for (final line in lines) {
      if (!await _needsLineEnqueue(line.id, isSales: true)) continue;
      await _syncQueue.enqueueRowMutation(
        businessId: businessId,
        entityType: _salesLineEntity,
        entityId: line.id,
        operation: SyncQueueOperation.create,
        payload: _salesLinePayload(line, documentId),
        deviceId: _deviceIdReader?.call(),
        priority: SyncQueuePriority.high,
        clientUpdatedAt: now,
      );
    }
  }

  Future<void> _enqueuePurchaseLines(
    String businessId,
    String documentId,
    List<PurchaseDocumentLineDto> lines,
  ) async {
    final now = DateTime.now().toUtc();
    for (final line in lines) {
      if (!await _needsLineEnqueue(line.id, isSales: false)) continue;
      await _syncQueue.enqueueRowMutation(
        businessId: businessId,
        entityType: _purchaseLineEntity,
        entityId: line.id,
        operation: SyncQueueOperation.create,
        payload: _purchaseLinePayload(line, documentId),
        deviceId: _deviceIdReader?.call(),
        priority: SyncQueuePriority.high,
        clientUpdatedAt: now,
      );
    }
  }

  Future<bool> _hasInFlightRowJob(String entityId, String entityType) async {
    final jobs = await _syncQueue.listJobsForEntity(entityId);
    return jobs.any(
      (j) =>
          j.kind == SyncQueueKind.row &&
          j.entityType == entityType &&
          _isInFlight(j),
    );
  }

  Future<bool> _needsLineEnqueue(
    String lineId, {
    required bool isSales,
  }) async {
    final localVersion = isSales
        ? await _salesLocal.getLineSyncVersion(lineId)
        : await _purchaseLocal.getLineSyncVersion(lineId);
    if ((localVersion ?? 0) > 0) return false;

    final jobs = await _syncQueue.listJobsForEntity(lineId);
    return !jobs.any(
      (j) =>
          j.kind == SyncQueueKind.row &&
          j.status != SyncQueueStatus.cancelled &&
          j.status != SyncQueueStatus.completed,
    );
  }

  static bool _isInFlight(SyncJob job) {
    return job.status == SyncQueueStatus.pending ||
        job.status == SyncQueueStatus.running;
  }

  static Map<String, dynamic> _salesLinePayload(
    SalesDocumentLineDto line,
    String salesDocumentId,
  ) {
    return {
      'sales_document_id': salesDocumentId,
      'item_id': line.itemId,
      'quantity': line.quantity,
      'unit': line.unit,
      'unit_price': line.unitPrice,
      if (line.marketPrice != null) 'market_price': line.marketPrice,
      'discount_amount': line.discountAmount,
      'tax_type': line.taxType,
      'tax_rate': line.taxRate,
      'cgst_amount': line.cgstAmount,
      'sgst_amount': line.sgstAmount,
      'igst_amount': line.igstAmount,
      'line_total': line.lineTotal,
      'sort_order': line.sortOrder,
      if (line.serialNo != null) 'serial_no': line.serialNo,
      if (line.batchNo != null) 'batch_no': line.batchNo,
      if (line.modelNo != null) 'model_no': line.modelNo,
      if (line.expDate != null) 'exp_date': line.expDate,
      if (line.mfgDate != null) 'mfg_date': line.mfgDate,
      if (line.size != null) 'size': line.size,
      if (line.freeQuantity != null) 'free_quantity': line.freeQuantity,
      if (line.packetCount != null) 'packet_count': line.packetCount,
    };
  }

  static Map<String, dynamic> _purchaseLinePayload(
    PurchaseDocumentLineDto line,
    String purchaseDocumentId,
  ) {
    return {
      'purchase_document_id': purchaseDocumentId,
      'item_id': line.itemId,
      'quantity': line.quantity,
      'unit': line.unit,
      'unit_price': line.unitPrice,
      'discount_amount': line.discountAmount,
      'tax_type': line.taxType,
      'tax_rate': line.taxRate,
      'cgst_amount': line.cgstAmount,
      'sgst_amount': line.sgstAmount,
      'igst_amount': line.igstAmount,
      'line_total': line.lineTotal,
      'sort_order': line.sortOrder,
      if (line.freeQuantity != null) 'free_quantity': line.freeQuantity,
      if (line.packetCount != null) 'packet_count': line.packetCount,
    };
  }
}
