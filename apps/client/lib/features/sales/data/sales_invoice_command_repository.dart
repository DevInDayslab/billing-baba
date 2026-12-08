import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/core/sync/models/sync_job.dart';
import 'package:billing_baba/core/sync/queue/sync_queue.dart';
import 'package:billing_baba/features/documents/application/document_number_preview.dart';
import 'package:billing_baba/features/documents/data/local_document_number_service.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_settings.dart';
import 'package:billing_baba/features/inventory/data/inventory_document_stock_applier.dart';
import 'package:billing_baba/features/sales/data/sales_document_payload_builder.dart';
import 'package:billing_baba/features/sales/data/sale_batch_allocator.dart';
import 'package:billing_baba/features/sales/data/sales_local_data_source.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/features/sales/models/sales_document_draft_input.dart';
import 'package:billing_baba/features/sales/sales_constants.dart';
import 'package:billing_baba/features/sales/utils/sale_line_item_tax.dart';
import 'package:billing_baba/features/sales/utils/sale_line_tracking_codec.dart';
import 'package:billing_baba/shared/documents/document_line_id.dart';
import 'package:uuid/uuid.dart';
import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';

const _uuid = Uuid();
const _salesDocumentsEntity = 'sales_documents';
const _salesDocumentLinesEntity = 'sales_document_lines';

/// Payment fields for atomic finalize_sale command payload.
class FinalizeSalePaymentCommand {
  const FinalizeSalePaymentCommand({
    required this.amount,
    required this.paymentMode,
    this.bankAccountId,
    this.shortPaymentHandling,
    this.shortfallAmount,
  });

  final String amount;
  final String paymentMode;
  final String? bankAccountId;
  final String? shortPaymentHandling;
  final String? shortfallAmount;
}

/// Local-first tax invoice writes + SyncQueue enqueue (hybrid ADR-025).
class SalesInvoiceCommandRepository {
  SalesInvoiceCommandRepository({
    required this._local,
    required this._syncQueue,
    required this._numbering,
    required this._businessIdReader,
    this._settingsReader,
    this._deviceIdReader,
    this._stockApplier,
    this._batchAllocator,
  });

  final SalesLocalDataSource _local;
  final SyncQueue _syncQueue;
  final LocalDocumentNumberService _numbering;
  final Future<SaleInvoiceSettings?> Function()? _settingsReader;
  final String Function() _businessIdReader;
  final String? Function()? _deviceIdReader;
  final InventoryDocumentStockApplier? _stockApplier;
  final SaleBatchAllocator? _batchAllocator;

  String _requireBusinessId() {
    final id = _businessIdReader().trim();
    if (id.isEmpty) {
      throw StateError('No business selected for sales invoice operations');
    }
    return id;
  }

  Future<SalesDocumentDto> saveDraft(
    SalesDocumentDraftInput input, {
    required Map<String, String> itemNameToId,
  }) async {
    assertLicensedMutation();
    final businessId = _requireBusinessId();
    final now = DateTime.now().toUtc();
    final documentId = input.documentId ?? _uuid.v4();
    final isCreate = input.documentId == null;

    final existing = isCreate ? null : await _local.getDocument(documentId);
    final existingLineIds = existing == null
        ? <String>{}
        : existing.lines.map((line) => line.id).toSet();

    final requested = input.requestedDocumentNumber?.trim();
    String? documentNumber = existing?.documentNumber;
    if (documentNumber == null) {
      if (requested != null && requested.isNotEmpty) {
        documentNumber = requested;
      } else {
        final settings = await _settingsReader?.call();
        documentNumber = await allocateFormattedDocumentNumber(
          numbering: _numbering,
          businessId: businessId,
          documentSeries: input.documentSeries,
          settings: settings,
        );
      }
    }

    final lineTaxOptions = SaleLineTaxOptions(
      calculateTaxBasedOnMrp: input.calculateTaxBasedOnMrp,
    );

    final totals = computeSalesTotals(
      items: input.items,
      taxOption: input.taxOption,
      lineTaxOptions: lineTaxOptions,
    );
    final documentDate = apiDocumentDateFromInput(
      documentDate: input.documentDate,
      documentTime: input.documentTime,
    );

    final documentType = input.documentType.apiValue;
    final syncPosSessionId = _syncPosSessionId(input.posSessionId);

    final lineRows = <SalesDocumentLineLocalData>[];
    var sortOrder = 0;
    for (final item in input.items) {
      final itemId = item.itemId ?? itemNameToId[item.itemName.trim()];
      if (itemId == null || itemId.isEmpty) continue;
      final lineId = ensureDocumentLineId(item.serverLineId ?? item.id);
      final tracking = SaleLineTrackingCodec.localStorageFields(item);
      lineRows.add(
        SalesDocumentLineLocalData(
          id: lineId,
          businessId: businessId,
          salesDocumentId: documentId,
          itemId: itemId,
          quantity: money(item.qty),
          unit: item.unit,
          unitPrice: money(item.pricePerUnit),
          marketPrice: item.mrp > 0 ? money(item.mrp) : null,
          discountAmount: money(
            item.qty * item.pricePerUnit * item.discountPercent / 100,
          ),
          taxType: item.taxPercent > 0 ? 'cgst_sgst' : 'none',
          taxRate: money(item.taxPercent),
          cgstAmount: money(saleLineTax(item, options: lineTaxOptions) / 2),
          sgstAmount: money(saleLineTax(item, options: lineTaxOptions) / 2),
          igstAmount: '0',
          cessRate: '0',
          cessAmount: '0',
          lineTotal: money(saleLineAmount(item, options: lineTaxOptions)),
          serialNo: tracking.serialNo,
          batchNo: tracking.batchNo,
          modelNo: tracking.modelNo,
          expDate: tracking.expDate,
          mfgDate: tracking.mfgDate,
          size: tracking.size,
          freeQuantity: SaleLineTrackingCodec.freeQuantityStorage(item),
          packetCount: SaleLineTrackingCodec.packetCountStorage(item),
          batchAllocations: tracking.batchAllocations,
          sortOrder: sortOrder++,
          syncVersion: 0,
          isDeleted: false,
          createdAt: now,
          updatedAt: now,
          deviceId: _deviceIdReader?.call(),
        ),
      );
    }

    await _local.runInTransaction(() async {
      await _local.upsertDocument(
        id: documentId,
        businessId: businessId,
        documentType: documentType,
        status: 'draft',
        documentNumber: documentNumber,
        documentSeries: input.documentSeries,
        partyId: input.partyId,
        isGstFormal: input.isGstFormal,
        subtotal: totals.subtotal,
        discountTotal: totals.discountTotal,
        taxAmount: totals.taxAmount,
        totalAmount: totals.totalAmount,
        documentDate: documentDate,
        convertedFromId: input.convertedFromId,
        notes: input.notes,
        godownId: input.godownId,
        paidAmount: existing?.paidAmount ?? '0',
        paymentMode: existing?.paymentMode,
        syncVersion: existing == null
            ? 0
            : (await _local.getHeaderSyncVersion(documentId) ?? 0),
        createdAt: existing == null
            ? now
            : DateTime.parse(existing.createdAt).toUtc(),
        updatedAt: now,
        deviceId: _deviceIdReader?.call(),
      );

      await _local.replaceLines(
        businessId: businessId,
        salesDocumentId: documentId,
        lines: lineRows,
      );
    });

    final newLineIds = lineRows.map((line) => line.id).toSet();
    final removedLineIds = existingLineIds.difference(newLineIds);
    for (final removedId in removedLineIds) {
      await _syncQueue.enqueueRowMutation(
        businessId: businessId,
        entityType: _salesDocumentLinesEntity,
        entityId: removedId,
        operation: SyncQueueOperation.delete,
        payload: {'sales_document_id': documentId},
        deviceId: _deviceIdReader?.call(),
        clientUpdatedAt: now,
      );
    }

    final headerPayload = buildSalesDocumentRowPayload(
      documentType: documentType,
      documentSeries: input.documentSeries,
      partyId: input.partyId,
      isGstFormal: input.isGstFormal,
      documentNumber: documentNumber,
      documentDate: documentDate,
      convertedFromId: input.convertedFromId,
      notes: input.notes,
      posSessionId: syncPosSessionId,
      subtotal: totals.subtotal,
      discountTotal: totals.discountTotal,
      taxAmount: totals.taxAmount,
      totalAmount: totals.totalAmount,
    );

    await _syncQueue.enqueueRowMutation(
      businessId: businessId,
      entityType: _salesDocumentsEntity,
      entityId: documentId,
      operation: isCreate
          ? SyncQueueOperation.create
          : SyncQueueOperation.update,
      payload: headerPayload,
      deviceId: _deviceIdReader?.call(),
      priority: SyncQueuePriority.high,
      baseSyncVersion: isCreate
          ? 0
          : (await _local.getHeaderSyncVersion(documentId) ?? 0),
      clientUpdatedAt: now,
    );

    for (final item in input.items) {
      final itemId = item.itemId ?? itemNameToId[item.itemName.trim()];
      if (itemId == null || itemId.isEmpty) continue;
      final lineId = ensureDocumentLineId(item.serverLineId ?? item.id);
      await _syncQueue.enqueueRowMutation(
        businessId: businessId,
        entityType: _salesDocumentLinesEntity,
        entityId: lineId,
        operation: item.serverLineId == null
            ? SyncQueueOperation.create
            : SyncQueueOperation.update,
        payload: buildSalesLineRowPayload(
          salesDocumentId: documentId,
          itemId: itemId,
          item: item,
          sortOrder: lineRows.indexWhere((l) => l.id == lineId),
          taxOption: input.taxOption,
          lineTaxOptions: lineTaxOptions,
        ),
        deviceId: _deviceIdReader?.call(),
        priority: SyncQueuePriority.high,
        clientUpdatedAt: now,
      );
    }

    return (await _local.getDocument(documentId))!;
  }

  Future<void> finalize({
    required String documentId,
    String? localDocumentNumber,
    String? godownId,
    FinalizeSalePaymentCommand? payment,
    List<FinalizeSalePaymentCommand>? payments,
  }) async {
    assertLicensedMutation();
    final businessId = _requireBusinessId();
    final document = await _local.getDocument(documentId);
    if (document == null) {
      throw StateError('Sales document not found locally');
    }

    final settings = await _settingsReader?.call();
    final localNumber = resolveLocalDocumentNumberForSync(
      explicit: localDocumentNumber,
      storedDocumentNumber: document.documentNumber,
      documentSeries: document.documentSeries,
      settings: settings,
    );
    final now = DateTime.now().toUtc();
    final paidAmount = _resolveFinalizePaidAmount(
      payment: payment,
      payments: payments,
    );
    final paymentMode = _resolveFinalizePaymentMode(
      payment: payment,
      payments: payments,
    );

    // Pin the godown and the batches this document takes stock from.
    final documentGodown = await _batchAllocator?.resolveGodown(
      businessId: businessId,
      documentId: documentId,
      godownId: godownId,
    );
    final allocationChanges =
        await _batchAllocator?.allocate(
          businessId: businessId,
          document: document,
          godownId: godownId,
        ) ??
        const <String, String?>{};

    await _local.upsertDocument(
      id: documentId,
      businessId: businessId,
      documentType: document.documentType,
      status: 'finalized',
      documentNumber: document.documentNumber,
      documentSeries: document.documentSeries,
      partyId: document.partyId,
      isGstFormal: document.isGstFormal,
      subtotal: document.subtotal,
      discountTotal: document.discountTotal,
      taxAmount: document.taxAmount,
      totalAmount: document.totalAmount,
      documentDate: document.documentDate,
      convertedFromId: document.convertedFromId,
      notes: document.notes,
      godownId: documentGodown != null && documentGodown.isNotEmpty
          ? documentGodown
          : await _local.getDocumentGodownId(documentId),
      paidAmount: paidAmount,
      paymentMode: paymentMode,
      syncVersion: await _local.getHeaderSyncVersion(documentId) ?? 0,
      createdAt: DateTime.parse(document.createdAt).toUtc(),
      updatedAt: now,
      deviceId: _deviceIdReader?.call(),
    );

    for (final change in allocationChanges.entries) {
      await _syncQueue.enqueueRowMutation(
        businessId: businessId,
        entityType: _salesDocumentLinesEntity,
        entityId: change.key,
        operation: SyncQueueOperation.update,
        payload: {'batch_allocations': change.value},
        deviceId: _deviceIdReader?.call(),
        priority: SyncQueuePriority.high,
        clientUpdatedAt: now,
      );
    }

    final commandPayload = <String, dynamic>{
      'document_id': documentId,
      'local_document_number': localNumber,
      if (godownId != null && godownId.isNotEmpty) 'godown_id': godownId,
    };

    if (payments != null && payments.isNotEmpty) {
      commandPayload['payments'] = payments
          .map(
            (p) => {
              'amount': p.amount,
              'payment_mode': p.paymentMode,
              if (p.bankAccountId != null) 'bank_account_id': p.bankAccountId,
            },
          )
          .toList();
    } else if (payment != null &&
        double.tryParse(payment.amount) != null &&
        double.parse(payment.amount) > 0) {
      commandPayload['payment'] = {
        'amount': payment.amount,
        'payment_mode': payment.paymentMode,
        if (payment.bankAccountId != null)
          'bank_account_id': payment.bankAccountId,
        if (payment.shortPaymentHandling != null)
          'short_payment_handling': payment.shortPaymentHandling,
        if (payment.shortfallAmount != null)
          'shortfall_amount': payment.shortfallAmount,
      };
    }

    final commandId = _uuid.v4();

    await _syncQueue.enqueueCommand(
      businessId: businessId,
      command: 'finalize_sale',
      commandId: commandId,
      payload: commandPayload,
      deviceId: _deviceIdReader?.call(),
      entityType: _salesDocumentsEntity,
      entityId: documentId,
      priority: SyncQueuePriority.high,
    );

    await _stockApplier?.applySalesDocument(
      businessId: businessId,
      documentId: documentId,
      godownId: godownId,
      deviceId: _deviceIdReader?.call(),
    );
  }

  Future<void> deleteDraft(String documentId) async {
    assertLicensedMutation();
    final businessId = _requireBusinessId();
    final document = await _local.getDocument(documentId);
    if (document == null) {
      return;
    }

    final now = DateTime.now().toUtc();
    await _local.softDeleteDocument(documentId, now);

    final headerSyncVersion =
        await _local.getHeaderSyncVersion(documentId) ?? 0;

    await _syncQueue.enqueueRowMutation(
      businessId: businessId,
      entityType: _salesDocumentsEntity,
      entityId: documentId,
      operation: SyncQueueOperation.delete,
      payload: {},
      deviceId: _deviceIdReader?.call(),
      baseSyncVersion: headerSyncVersion,
      clientUpdatedAt: now,
    );

    for (final line in document.lines) {
      await _syncQueue.enqueueRowMutation(
        businessId: businessId,
        entityType: _salesDocumentLinesEntity,
        entityId: line.id,
        operation: SyncQueueOperation.delete,
        payload: {'sales_document_id': documentId},
        deviceId: _deviceIdReader?.call(),
        clientUpdatedAt: now,
      );
    }
  }

  Future<List<SalesDocumentDto>> listTaxInvoices() {
    return listByDocumentType(SalesDocumentType.taxInvoice);
  }

  Future<List<SalesDocumentDto>> listByDocumentType(SalesDocumentType type) {
    return _local.listByType(
      businessId: _requireBusinessId(),
      documentType: type.apiValue,
    );
  }

  Future<SalesDocumentDto?> getDocument(String id) => _local.getDocument(id);

  /// Local-only POS sessions are not pushed to the server.
  static String? _syncPosSessionId(String? sessionId) {
    if (sessionId == null || sessionId.isEmpty) return null;
    if (sessionId.startsWith('local-pos-')) return null;
    return sessionId;
  }

  String _resolveFinalizePaidAmount({
    FinalizeSalePaymentCommand? payment,
    List<FinalizeSalePaymentCommand>? payments,
  }) {
    if (payments != null && payments.isNotEmpty) {
      final total = payments.fold<double>(
        0,
        (sum, entry) => sum + (double.tryParse(entry.amount) ?? 0),
      );
      return total.toStringAsFixed(4);
    }
    return payment?.amount ?? '0';
  }

  String? _resolveFinalizePaymentMode({
    FinalizeSalePaymentCommand? payment,
    List<FinalizeSalePaymentCommand>? payments,
  }) {
    if (payment != null) return payment.paymentMode;
    if (payments == null || payments.isEmpty) return null;
    final modes = payments.map((entry) => entry.paymentMode).toSet();
    if (modes.length == 1) return modes.first;
    return 'multi';
  }
}
