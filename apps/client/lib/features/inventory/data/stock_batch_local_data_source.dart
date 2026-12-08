import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/features/inventory/data/godown_local_source.dart';
import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:billing_baba/features/inventory/utils/item_inventory_tracking_codec.dart';
import 'package:drift/drift.dart';

/// Derives per-batch stock from finalized documents and item opening batches.
///
/// Nothing is stored: every call folds the current rows, so edited, deleted or
/// returned documents correct the batches without any reversal bookkeeping.
class StockBatchLocalDataSource {
  StockBatchLocalDataSource(this._db) : _godowns = GodownLocalSource(_db);

  final AppDatabase _db;
  final GodownLocalSource _godowns;

  /// Sale-side document types that take stock out, as in the stock applier.
  static const outboundSaleTypes = {
    'tax_invoice',
    'bill_of_supply',
    'normal_invoice',
    'pos',
    'delivery_challan',
  };

  Future<List<StockBatch>> loadBatches({
    required String businessId,
    String? itemId,
    String? godownId,
    String? excludeSalesDocumentId,
  }) async {
    final movements = await movementsForBusiness(
      businessId,
      excludeSalesDocumentId: excludeSalesDocumentId,
    );
    return foldBatches(
      movements.where(
        (m) =>
            (itemId == null || m.batch.itemId == itemId) &&
            (godownId == null || m.batch.godownId == godownId),
      ),
    );
  }

  /// [excludeSalesDocumentId] leaves one sale out, so its own allocation can be
  /// recomputed without counting the stock it already holds.
  Future<List<BatchMovement>> movementsForBusiness(
    String businessId, {
    String? excludeSalesDocumentId,
  }) async {
    final defaultGodown = await _godowns.getDefaultGodownId(businessId) ?? '';
    return [
      ...await _purchaseMovements(businessId, defaultGodown),
      ...await _saleMovements(
        businessId,
        defaultGodown,
        excludeSalesDocumentId,
      ),
      ...await _openingMovements(businessId, defaultGodown),
    ];
  }

  Future<List<BatchMovement>> _purchaseMovements(
    String businessId,
    String defaultGodown,
  ) async {
    final headers =
        await (_db.select(_db.purchaseDocumentsLocal)..where(
              (t) =>
                  t.businessId.equals(businessId) &
                  t.status.equals('finalized') &
                  t.isDeleted.equals(false) &
                  t.documentType.isIn(const [
                    'purchase_bill',
                    'purchase_return',
                  ]),
            ))
            .get();
    if (headers.isEmpty) return const [];
    final byId = {for (final h in headers) h.id: h};

    final lines =
        await (_db.select(_db.purchaseDocumentLinesLocal)..where(
              (t) =>
                  t.businessId.equals(businessId) &
                  t.isDeleted.equals(false) &
                  t.purchaseDocumentId.isIn(byId.keys.toList()),
            ))
            .get();

    final out = <BatchMovement>[];
    for (final line in lines) {
      final header = byId[line.purchaseDocumentId];
      if (header == null) continue;
      final batchNo = (line.batchNo ?? '').trim();
      final exp = _parseDate(line.expDate);
      if (batchNo.isEmpty && exp == null) continue;
      final qty = double.tryParse(line.quantity) ?? 0;
      if (qty <= 0) continue;
      out.add(
        BatchMovement(
          batch: BatchIdentity(
            itemId: line.itemId,
            godownId: _godown(header.godownId, defaultGodown),
            batchNo: batchNo,
            expDate: exp,
            mfgDate: _parseDate(line.mfgDate),
          ),
          qtyDelta: header.documentType == 'purchase_return' ? -qty : qty,
        ),
      );
    }
    return out;
  }

  Future<List<BatchMovement>> _saleMovements(
    String businessId,
    String defaultGodown,
    String? excludeSalesDocumentId,
  ) async {
    final headers =
        await (_db.select(_db.salesDocumentsLocal)..where(
              (t) =>
                  t.businessId.equals(businessId) &
                  t.status.equals('finalized') &
                  t.isDeleted.equals(false) &
                  t.id.equals(excludeSalesDocumentId ?? '').not() &
                  t.documentType.isIn([...outboundSaleTypes, 'sales_return']),
            ))
            .get();
    if (headers.isEmpty) return const [];
    final byId = {for (final h in headers) h.id: h};

    final lines =
        await (_db.select(_db.salesDocumentLinesLocal)..where(
              (t) =>
                  t.businessId.equals(businessId) &
                  t.isDeleted.equals(false) &
                  t.batchAllocations.isNotNull() &
                  t.salesDocumentId.isIn(byId.keys.toList()),
            ))
            .get();

    final out = <BatchMovement>[];
    for (final line in lines) {
      final header = byId[line.salesDocumentId];
      if (header == null) continue;
      final sign = header.documentType == 'sales_return' ? 1.0 : -1.0;
      for (final alloc in BatchAllocation.listFromJson(line.batchAllocations)) {
        if (alloc.qty <= 0) continue;
        out.add(
          BatchMovement(
            batch: BatchIdentity(
              itemId: line.itemId,
              godownId: _godown(header.godownId, defaultGodown),
              batchNo: alloc.batchNo,
              expDate: alloc.expDate,
              mfgDate: alloc.mfgDate,
            ),
            qtyDelta: sign * alloc.qty,
          ),
        );
      }
    }
    return out;
  }

  Future<List<BatchMovement>> _openingMovements(
    String businessId,
    String defaultGodown,
  ) async {
    final items =
        await (_db.select(_db.itemsLocal)..where(
              (t) =>
                  t.businessId.equals(businessId) &
                  t.isDeleted.equals(false) &
                  t.customFields.isNotNull(),
            ))
            .get();
    final out = <BatchMovement>[];
    for (final item in items) {
      for (final row in ItemInventoryTrackingCodec.openingBatchesFrom(
        item.customFields,
      )) {
        if (row.openingQty <= 0) continue;
        out.add(
          BatchMovement(
            batch: BatchIdentity(
              itemId: item.id,
              godownId: defaultGodown,
              batchNo: row.batchNo.trim(),
              expDate: row.expDate,
              mfgDate: row.mfgDate,
            ),
            qtyDelta: row.openingQty,
          ),
        );
      }
    }
    return out;
  }

  static String _godown(String? documentGodown, String defaultGodown) {
    if (documentGodown != null &&
        documentGodown.isNotEmpty &&
        documentGodown != 'default') {
      return documentGodown;
    }
    return defaultGodown;
  }

  static DateTime? _parseDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw.trim());
  }
}
