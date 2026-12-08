import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/core/sync/engine/sync_apply_guard.dart';
import 'package:drift/drift.dart';

/// Applies pull/ack updates for `sales_documents` and `sales_document_lines`.
class SalesDocumentSync {
  SalesDocumentSync(this._db);

  final AppDatabase _db;

  Future<void> applyChange({
    required String businessId,
    required String entityType,
    required String entityId,
    required int syncVersion,
    required DateTime updatedAt,
    required bool isDeleted,
    DateTime? deletedAt,
    String? deviceId,
    Map<String, dynamic>? payload,
  }) async {
    if (entityType == 'sales_documents') {
      await _applyDocumentChange(
        businessId: businessId,
        entityId: entityId,
        syncVersion: syncVersion,
        updatedAt: updatedAt,
        isDeleted: isDeleted,
        deletedAt: deletedAt,
        deviceId: deviceId,
        payload: payload,
      );
      return;
    }
    if (entityType == 'sales_document_lines') {
      await _applyLineChange(
        businessId: businessId,
        entityId: entityId,
        syncVersion: syncVersion,
        updatedAt: updatedAt,
        isDeleted: isDeleted,
        deletedAt: deletedAt,
        deviceId: deviceId,
        payload: payload,
      );
    }
  }

  Future<void> updateAckMeta({
    required String entityType,
    required String entityId,
    required int syncVersion,
    required DateTime updatedAt,
    String? deviceId,
  }) async {
    if (entityType == 'sales_documents') {
      await (_db.update(
        _db.salesDocumentsLocal,
      )..where((t) => t.id.equals(entityId))).write(
        SalesDocumentsLocalCompanion(
          syncVersion: Value(syncVersion),
          updatedAt: Value(updatedAt.toUtc()),
          deviceId: Value(deviceId),
        ),
      );
      return;
    }
    if (entityType == 'sales_document_lines') {
      await (_db.update(
        _db.salesDocumentLinesLocal,
      )..where((t) => t.id.equals(entityId))).write(
        SalesDocumentLinesLocalCompanion(
          syncVersion: Value(syncVersion),
          updatedAt: Value(updatedAt.toUtc()),
          deviceId: Value(deviceId),
        ),
      );
    }
  }

  Future<void> _applyDocumentChange({
    required String businessId,
    required String entityId,
    required int syncVersion,
    required DateTime updatedAt,
    required bool isDeleted,
    DateTime? deletedAt,
    String? deviceId,
    Map<String, dynamic>? payload,
  }) async {
    final existing = await (_db.select(
      _db.salesDocumentsLocal,
    )..where((t) => t.id.equals(entityId))).getSingleOrNull();

    if (!shouldApplyPullChange(
      incomingSyncVersion: syncVersion,
      existingSyncVersion: existing?.syncVersion,
      isDeleted: isDeleted,
    )) {
      return;
    }

    if (isDeleted) {
      await _db
          .into(_db.salesDocumentsLocal)
          .insertOnConflictUpdate(
            SalesDocumentsLocalCompanion.insert(
              id: entityId,
              businessId: businessId,
              documentType:
                  existing?.documentType ??
                  _str(payload, 'document_type') ??
                  'tax_invoice',
              documentSeries:
                  existing?.documentSeries ??
                  _str(payload, 'document_series') ??
                  'INV',
              documentDate:
                  existing?.documentDate ??
                  _str(payload, 'document_date') ??
                  updatedAt.toUtc().toIso8601String(),
              syncVersion: Value(syncVersion),
              createdAt: (existing?.createdAt ?? updatedAt).toUtc(),
              updatedAt: updatedAt.toUtc(),
              deletedAt: Value((deletedAt ?? updatedAt).toUtc()),
              isDeleted: const Value(true),
              deviceId: Value(deviceId),
            ),
          );
      return;
    }

    await _db
        .into(_db.salesDocumentsLocal)
        .insertOnConflictUpdate(
          SalesDocumentsLocalCompanion.insert(
            id: entityId,
            businessId: businessId,
            documentType:
                _str(payload, 'document_type') ??
                existing?.documentType ??
                'tax_invoice',
            status: Value(
              _str(payload, 'status') ?? existing?.status ?? 'draft',
            ),
            documentNumber: Value(
              _str(payload, 'document_number') ?? existing?.documentNumber,
            ),
            documentSeries:
                _str(payload, 'document_series') ??
                existing?.documentSeries ??
                'INV',
            partyId: Value(
              pulledValue(
                payload,
                'party_id',
                _str(payload, 'party_id'),
                existing?.partyId,
              ),
            ),
            isGstFormal: Value(
              payload?['is_gst_formal'] as bool? ??
                  existing?.isGstFormal ??
                  false,
            ),
            partyStateCode: Value(
              pulledValue(
                payload,
                'party_state_code',
                _str(payload, 'party_state_code'),
                existing?.partyStateCode,
              ),
            ),
            subtotal: Value(
              _str(payload, 'subtotal') ?? existing?.subtotal ?? '0',
            ),
            discountTotal: Value(
              _str(payload, 'discount_total') ?? existing?.discountTotal ?? '0',
            ),
            taxAmount: Value(
              _str(payload, 'tax_amount') ?? existing?.taxAmount ?? '0',
            ),
            totalAmount: Value(
              _str(payload, 'total_amount') ?? existing?.totalAmount ?? '0',
            ),
            paidAmount: Value(
              _str(payload, 'paid_amount') ?? existing?.paidAmount ?? '0',
            ),
            paymentMode: Value(
              pulledValue(
                payload,
                'payment_mode',
                _str(payload, 'payment_mode'),
                existing?.paymentMode,
              ),
            ),
            documentDate:
                _str(payload, 'document_date') ??
                existing?.documentDate ??
                updatedAt.toUtc().toIso8601String(),
            convertedFromId: Value(
              pulledValue(
                payload,
                'converted_from_id',
                _str(payload, 'converted_from_id'),
                existing?.convertedFromId,
              ),
            ),
            originalDocumentId: Value(
              pulledValue(
                payload,
                'original_document_id',
                _str(payload, 'original_document_id'),
                existing?.originalDocumentId,
              ),
            ),
            originalDocumentNumber: Value(
              pulledValue(
                payload,
                'original_document_number',
                _str(payload, 'original_document_number'),
                existing?.originalDocumentNumber,
              ),
            ),
            originalDocumentDate: Value(
              pulledValue(
                payload,
                'original_document_date',
                _str(payload, 'original_document_date'),
                existing?.originalDocumentDate,
              ),
            ),
            supplyType: Value(
              _str(payload, 'supply_type') ??
                  existing?.supplyType ??
                  'domestic',
            ),
            godownId: Value(
              pulledValue(
                payload,
                'godown_id',
                _str(payload, 'godown_id'),
                existing?.godownId,
              ),
            ),
            notes: Value(
              pulledValue(
                payload,
                'notes',
                _str(payload, 'notes'),
                existing?.notes,
              ),
            ),
            syncVersion: Value(syncVersion),
            createdAt: (existing?.createdAt ?? updatedAt).toUtc(),
            updatedAt: updatedAt.toUtc(),
            deviceId: Value(deviceId),
          ),
        );
  }

  Future<void> _applyLineChange({
    required String businessId,
    required String entityId,
    required int syncVersion,
    required DateTime updatedAt,
    required bool isDeleted,
    DateTime? deletedAt,
    String? deviceId,
    Map<String, dynamic>? payload,
  }) async {
    final existing = await (_db.select(
      _db.salesDocumentLinesLocal,
    )..where((t) => t.id.equals(entityId))).getSingleOrNull();

    if (!shouldApplyPullChange(
      incomingSyncVersion: syncVersion,
      existingSyncVersion: existing?.syncVersion,
      isDeleted: isDeleted,
    )) {
      return;
    }

    if (isDeleted) {
      await _db
          .into(_db.salesDocumentLinesLocal)
          .insertOnConflictUpdate(
            SalesDocumentLinesLocalCompanion.insert(
              id: entityId,
              businessId: businessId,
              salesDocumentId:
                  existing?.salesDocumentId ??
                  _str(payload, 'sales_document_id') ??
                  '',
              itemId: existing?.itemId ?? _str(payload, 'item_id') ?? '',
              quantity: existing?.quantity ?? _str(payload, 'quantity') ?? '0',
              unit: existing?.unit ?? _str(payload, 'unit') ?? 'NONE',
              unitPrice:
                  existing?.unitPrice ?? _str(payload, 'unit_price') ?? '0',
              lineTotal:
                  existing?.lineTotal ?? _str(payload, 'line_total') ?? '0',
              syncVersion: Value(syncVersion),
              createdAt: (existing?.createdAt ?? updatedAt).toUtc(),
              updatedAt: updatedAt.toUtc(),
              deletedAt: Value((deletedAt ?? updatedAt).toUtc()),
              isDeleted: const Value(true),
              deviceId: Value(deviceId),
            ),
          );
      return;
    }

    await _db
        .into(_db.salesDocumentLinesLocal)
        .insertOnConflictUpdate(
          SalesDocumentLinesLocalCompanion.insert(
            id: entityId,
            businessId: businessId,
            salesDocumentId:
                _str(payload, 'sales_document_id') ??
                existing?.salesDocumentId ??
                '',
            itemId: _str(payload, 'item_id') ?? existing?.itemId ?? '',
            quantity: _str(payload, 'quantity') ?? existing?.quantity ?? '0',
            unit: _str(payload, 'unit') ?? existing?.unit ?? 'NONE',
            unitPrice:
                _str(payload, 'unit_price') ?? existing?.unitPrice ?? '0',
            marketPrice: Value(
              pulledValue(
                payload,
                'market_price',
                _str(payload, 'market_price'),
                existing?.marketPrice,
              ),
            ),
            discountAmount: Value(
              _str(payload, 'discount_amount') ??
                  existing?.discountAmount ??
                  '0',
            ),
            taxType: Value(
              _str(payload, 'tax_type') ?? existing?.taxType ?? 'none',
            ),
            taxRate: Value(
              _str(payload, 'tax_rate') ?? existing?.taxRate ?? '0',
            ),
            cgstAmount: Value(
              _str(payload, 'cgst_amount') ?? existing?.cgstAmount ?? '0',
            ),
            sgstAmount: Value(
              _str(payload, 'sgst_amount') ?? existing?.sgstAmount ?? '0',
            ),
            igstAmount: Value(
              _str(payload, 'igst_amount') ?? existing?.igstAmount ?? '0',
            ),
            cessRate: Value(
              _str(payload, 'cess_rate') ?? existing?.cessRate ?? '0',
            ),
            cessAmount: Value(
              _str(payload, 'cess_amount') ?? existing?.cessAmount ?? '0',
            ),
            lineTotal:
                _str(payload, 'line_total') ?? existing?.lineTotal ?? '0',
            serialNo: Value(
              pulledValue(
                payload,
                'serial_no',
                _str(payload, 'serial_no'),
                existing?.serialNo,
              ),
            ),
            batchNo: Value(
              pulledValue(
                payload,
                'batch_no',
                _str(payload, 'batch_no'),
                existing?.batchNo,
              ),
            ),
            modelNo: Value(
              pulledValue(
                payload,
                'model_no',
                _str(payload, 'model_no'),
                existing?.modelNo,
              ),
            ),
            expDate: Value(
              pulledValue(
                payload,
                'exp_date',
                _str(payload, 'exp_date'),
                existing?.expDate,
              ),
            ),
            mfgDate: Value(
              pulledValue(
                payload,
                'mfg_date',
                _str(payload, 'mfg_date'),
                existing?.mfgDate,
              ),
            ),
            size: Value(
              pulledValue(
                payload,
                'size',
                _str(payload, 'size'),
                existing?.size,
              ),
            ),
            batchAllocations: Value(
              pulledValue(
                payload,
                'batch_allocations',
                _str(payload, 'batch_allocations'),
                existing?.batchAllocations,
              ),
            ),
            sortOrder: Value(
              (payload?['sort_order'] as num?)?.toInt() ??
                  existing?.sortOrder ??
                  0,
            ),
            syncVersion: Value(syncVersion),
            createdAt: (existing?.createdAt ?? updatedAt).toUtc(),
            updatedAt: updatedAt.toUtc(),
            deviceId: Value(deviceId),
          ),
        );
  }

  String? _str(Map<String, dynamic>? payload, String key) {
    final value = payload?[key];
    return value?.toString();
  }
}
