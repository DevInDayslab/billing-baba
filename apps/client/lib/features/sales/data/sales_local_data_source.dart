import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/features/sales/sales_constants.dart';
import 'package:billing_baba/shared/utils/date_time_utils.dart';
import 'package:drift/drift.dart';

/// Drift-backed local store for sales documents. Does not enqueue SyncJobs.
class SalesLocalDataSource {
  SalesLocalDataSource(this._db);

  final AppDatabase _db;

  Future<T> runInTransaction<T>(Future<T> Function() action) {
    return _db.transaction(action);
  }

  Future<SalesDocumentDto?> getDocument(String id) async {
    final header =
        await (_db.select(_db.salesDocumentsLocal)
              ..where((t) => t.id.equals(id) & t.isDeleted.equals(false)))
            .getSingleOrNull();
    if (header == null) return null;

    final lines = await _linesForDocuments([id]);
    return _toDto(header, lines[id] ?? const []);
  }

  Future<List<SalesDocumentDto>> listByType({
    required String businessId,
    required String documentType,
  }) async {
    final headers =
        await (_db.select(_db.salesDocumentsLocal)
              ..where(
                (t) =>
                    t.businessId.equals(businessId) &
                    t.documentType.equals(documentType) &
                    t.isDeleted.equals(false),
              )
              ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
            .get();

    return _documentsFromHeaders(headers);
  }

  static const returnSourceDocumentTypes = [
    'pos',
    'tax_invoice',
    'bill_of_supply',
  ];

  Future<List<SalesDocumentDto>> listReturnSourceInvoices({
    required String businessId,
    required List<String> partyIds,
    bool includeWalkInNullParty = false,
    int limit = 5,
    DateTime? onDate,
    String? invoiceQuery,
  }) async {
    final ids = partyIds.where((id) => id.trim().isNotEmpty).toSet().toList();
    if (ids.isEmpty && !includeWalkInNullParty) {
      return const [];
    }

    final trimmedQuery = invoiceQuery?.trim().toLowerCase();
    final isSearch = trimmedQuery != null && trimmedQuery.isNotEmpty;
    // Universal match runs in memory; load a wider window than invoice-no SQL alone.
    final effectiveLimit = isSearch ? 100 : limit;

    final headers =
        await (_db.select(_db.salesDocumentsLocal)
              ..where(
                (t) {
                  var predicate =
                      t.businessId.equals(businessId) &
                      t.status.equals('finalized') &
                      t.isDeleted.equals(false) &
                      t.documentType.isIn(returnSourceDocumentTypes);

                  final Expression<bool> partyMatch;
                  if (includeWalkInNullParty && ids.isNotEmpty) {
                    partyMatch = t.partyId.isIn(ids) | t.partyId.isNull();
                  } else if (includeWalkInNullParty) {
                    partyMatch = t.partyId.isNull();
                  } else {
                    partyMatch = t.partyId.isIn(ids);
                  }
                  predicate &= partyMatch;

                  if (onDate != null) {
                    final dayStart = DateTime(
                      onDate.year,
                      onDate.month,
                      onDate.day,
                    );
                    final dayEnd = dayStart.add(const Duration(days: 1));
                    predicate &=
                        t.documentDate.isBiggerOrEqualValue(
                          DateTimeUtils.toApiIso(dayStart),
                        ) &
                        t.documentDate.isSmallerThanValue(
                          DateTimeUtils.toApiIso(dayEnd),
                        );
                  }

                  return predicate;
                },
              )
              ..orderBy([(t) => OrderingTerm.desc(t.documentDate)])
              ..limit(effectiveLimit))
            .get();

    return _documentsFromHeaders(headers);
  }

  Future<List<SalesDocumentDto>> listFinalizedReturnsForSource({
    required String businessId,
    required String sourceDocumentId,
  }) async {
    final headers =
        await (_db.select(_db.salesDocumentsLocal)..where(
              (t) =>
                  t.businessId.equals(businessId) &
                  t.documentType.equals(
                    SalesDocumentType.salesReturn.apiValue,
                  ) &
                  t.status.equals('finalized') &
                  t.convertedFromId.equals(sourceDocumentId) &
                  t.isDeleted.equals(false),
            ))
            .get();

    return _documentsFromHeaders(headers);
  }

  /// Caches a finalized sale document pulled from the API for offline return flow.
  Future<void> cacheFinalizedSalesDocument({
    required String businessId,
    required SalesDocumentDto dto,
  }) async {
    if (dto.status != 'finalized' || dto.lines.isEmpty) return;
    final existing = await getDocument(dto.id);
    if (existing != null && existing.lines.isNotEmpty) return;
    if (!returnSourceDocumentTypes.contains(dto.documentType) &&
        dto.documentType != SalesDocumentType.salesReturn.apiValue) {
      return;
    }

    final createdAt = DateTimeUtils.parseApiDateTime(dto.createdAt);
    final updatedAt = DateTimeUtils.parseApiDateTime(dto.updatedAt);
    await upsertDocument(
      id: dto.id,
      businessId: businessId,
      documentType: dto.documentType,
      status: dto.status,
      documentSeries: dto.documentSeries,
      isGstFormal: dto.isGstFormal,
      subtotal: dto.subtotal,
      discountTotal: dto.discountTotal,
      taxAmount: dto.taxAmount,
      totalAmount: dto.totalAmount,
      documentDate: dto.documentDate,
      syncVersion: 0,
      createdAt: createdAt,
      updatedAt: updatedAt,
      documentNumber: dto.documentNumber,
      partyId: dto.partyId,
      partyStateCode: dto.partyStateCode,
      convertedFromId: dto.convertedFromId,
      notes: dto.notes,
      paidAmount: dto.paidAmount,
      paymentMode: dto.paymentMode,
    );

    final lineRows = dto.lines
        .map(
          (line) => SalesDocumentLineLocalData(
            id: line.id,
            businessId: businessId,
            salesDocumentId: dto.id,
            itemId: line.itemId,
            quantity: line.quantity,
            unit: line.unit,
            unitPrice: line.unitPrice,
            marketPrice: line.marketPrice,
            discountAmount: line.discountAmount,
            taxType: line.taxType,
            taxRate: line.taxRate,
            cgstAmount: line.cgstAmount,
            sgstAmount: line.sgstAmount,
            igstAmount: line.igstAmount,
            cessRate: '0',
            cessAmount: '0',
            lineTotal: line.lineTotal,
            serialNo: line.serialNo,
            batchNo: line.batchNo,
            modelNo: line.modelNo,
            expDate: line.expDate,
            mfgDate: line.mfgDate,
            size: line.size,
            freeQuantity: line.freeQuantity,
            packetCount: line.packetCount,
            batchAllocations: line.batchAllocations,
            sortOrder: line.sortOrder,
            syncVersion: 0,
            isDeleted: false,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ),
        )
        .toList();

    await replaceLines(
      businessId: businessId,
      salesDocumentId: dto.id,
      lines: lineRows,
    );
  }

  /// Ids and creation times of live rows of [documentType] (headers only).
  Future<List<({String id, DateTime createdAt})>> listLiveIdsByType({
    required String businessId,
    required String documentType,
  }) async {
    final headers =
        await (_db.select(_db.salesDocumentsLocal)..where(
              (t) =>
                  t.businessId.equals(businessId) &
                  t.documentType.equals(documentType) &
                  t.isDeleted.equals(false),
            ))
            .get();
    return [
      for (final header in headers)
        (id: header.id, createdAt: header.createdAt),
    ];
  }

  Future<List<String>> listFinalizedDocumentIds(String businessId) async {
    final headers =
        await (_db.select(_db.salesDocumentsLocal)..where(
              (t) =>
                  t.businessId.equals(businessId) &
                  t.status.equals('finalized') &
                  t.isDeleted.equals(false),
            ))
            .get();
    return headers.map((header) => header.id).toList();
  }

  /// Stores the batch slices a finalized line consumed (null clears them).
  Future<void> setLineBatchAllocations({
    required String lineId,
    required String? allocationsJson,
    required DateTime updatedAt,
  }) {
    return (_db.update(_db.salesDocumentLinesLocal)
          ..where((t) => t.id.equals(lineId)))
        .write(
          SalesDocumentLinesLocalCompanion(
            batchAllocations: Value(allocationsJson),
            updatedAt: Value(updatedAt.toUtc()),
          ),
        );
  }

  Future<String?> getDocumentGodownId(String documentId) async {
    final header = await (_db.select(
      _db.salesDocumentsLocal,
    )..where((t) => t.id.equals(documentId))).getSingleOrNull();
    return header?.godownId;
  }

  Future<void> upsertDocument({
    required String id,
    required String businessId,
    required String documentType,
    required String status,
    required String documentSeries,
    required bool isGstFormal,
    required String subtotal,
    required String discountTotal,
    required String taxAmount,
    required String totalAmount,
    required String documentDate,
    required int syncVersion,
    required DateTime createdAt,
    required DateTime updatedAt,
    String? documentNumber,
    String? partyId,
    String? partyStateCode,
    String? convertedFromId,
    String? notes,
    String? godownId,
    String paidAmount = '0',
    String? paymentMode,
    String? deviceId,
  }) async {
    await _db
        .into(_db.salesDocumentsLocal)
        .insertOnConflictUpdate(
          SalesDocumentsLocalCompanion.insert(
            id: id,
            businessId: businessId,
            documentType: documentType,
            status: Value(status),
            documentNumber: Value(documentNumber),
            documentSeries: documentSeries,
            partyId: Value(partyId),
            isGstFormal: Value(isGstFormal),
            partyStateCode: Value(partyStateCode),
            subtotal: Value(subtotal),
            discountTotal: Value(discountTotal),
            taxAmount: Value(taxAmount),
            totalAmount: Value(totalAmount),
            documentDate: documentDate,
            convertedFromId: Value(convertedFromId),
            notes: Value(notes),
            godownId: Value(godownId),
            paidAmount: Value(paidAmount),
            paymentMode: Value(paymentMode),
            syncVersion: Value(syncVersion),
            createdAt: createdAt.toUtc(),
            updatedAt: updatedAt.toUtc(),
            deviceId: Value(deviceId),
          ),
        );
  }

  Future<void> replaceLines({
    required String businessId,
    required String salesDocumentId,
    required List<SalesDocumentLineLocalData> lines,
  }) async {
    await (_db.delete(
      _db.salesDocumentLinesLocal,
    )..where((t) => t.salesDocumentId.equals(salesDocumentId))).go();

    for (final line in lines) {
      await _db
          .into(_db.salesDocumentLinesLocal)
          .insertOnConflictUpdate(
            SalesDocumentLinesLocalCompanion.insert(
              id: line.id,
              businessId: businessId,
              salesDocumentId: salesDocumentId,
              itemId: line.itemId,
              quantity: line.quantity,
              unit: line.unit,
              unitPrice: line.unitPrice,
              marketPrice: Value(line.marketPrice),
              discountAmount: Value(line.discountAmount),
              taxType: Value(line.taxType),
              taxRate: Value(line.taxRate),
              cgstAmount: Value(line.cgstAmount),
              sgstAmount: Value(line.sgstAmount),
              igstAmount: Value(line.igstAmount),
              lineTotal: line.lineTotal,
              serialNo: Value(line.serialNo),
              batchNo: Value(line.batchNo),
              modelNo: Value(line.modelNo),
              expDate: Value(line.expDate),
              mfgDate: Value(line.mfgDate),
              size: Value(line.size),
              freeQuantity: Value(line.freeQuantity),
              packetCount: Value(line.packetCount),
              batchAllocations: Value(line.batchAllocations),
              sortOrder: Value(line.sortOrder),
              syncVersion: Value(line.syncVersion),
              createdAt: line.createdAt.toUtc(),
              updatedAt: line.updatedAt.toUtc(),
              deviceId: Value(line.deviceId),
            ),
          );
    }
  }

  Future<void> upsertLine(SalesDocumentLinesLocalCompanion line) {
    return _db.into(_db.salesDocumentLinesLocal).insertOnConflictUpdate(line);
  }

  Future<void> softDeleteDocument(String id, DateTime deletedAt) {
    return (_db.update(
      _db.salesDocumentsLocal,
    )..where((t) => t.id.equals(id))).write(
      SalesDocumentsLocalCompanion(
        isDeleted: const Value(true),
        deletedAt: Value(deletedAt.toUtc()),
        updatedAt: Value(deletedAt.toUtc()),
      ),
    );
  }

  Future<int?> getHeaderSyncVersion(String id) async {
    final row = await (_db.select(
      _db.salesDocumentsLocal,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row?.syncVersion;
  }

  Future<void> applyFinalizeAck({
    required String documentId,
    required String status,
    required String? documentNumber,
    required int syncVersion,
    required DateTime updatedAt,
    String? paidAmount,
    String? paymentMode,
  }) {
    return (_db.update(
      _db.salesDocumentsLocal,
    )..where((t) => t.id.equals(documentId))).write(
      SalesDocumentsLocalCompanion(
        status: Value(status),
        documentNumber: Value(documentNumber),
        syncVersion: Value(syncVersion),
        updatedAt: Value(updatedAt.toUtc()),
        paidAmount: paidAmount != null
            ? Value(paidAmount)
            : const Value.absent(),
        paymentMode: paymentMode != null
            ? Value(paymentMode)
            : const Value.absent(),
      ),
    );
  }

  Future<List<SalesDocumentDto>> _documentsFromHeaders(
    List<SalesDocumentLocalData> headers,
  ) async {
    if (headers.isEmpty) return const [];
    final linesByDocument = await _linesForDocuments(
      headers.map((header) => header.id).toList(),
    );
    return [
      for (final header in headers)
        _toDto(header, linesByDocument[header.id] ?? const []),
    ];
  }

  Future<Map<String, List<SalesDocumentLineLocalData>>> _linesForDocuments(
    List<String> documentIds,
  ) async {
    if (documentIds.isEmpty) return const {};
    final lines =
        await (_db.select(_db.salesDocumentLinesLocal)
              ..where(
                (t) =>
                    t.salesDocumentId.isIn(documentIds) &
                    t.isDeleted.equals(false),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
            .get();

    final grouped = <String, List<SalesDocumentLineLocalData>>{};
    for (final line in lines) {
      grouped.putIfAbsent(line.salesDocumentId, () => []).add(line);
    }
    return grouped;
  }

  SalesDocumentDto _toDto(
    SalesDocumentLocalData header,
    List<SalesDocumentLineLocalData> lines,
  ) {
    return SalesDocumentDto(
      id: header.id,
      documentType: header.documentType,
      status: header.status,
      documentNumber: header.documentNumber,
      documentSeries: header.documentSeries,
      partyId: header.partyId,
      isGstFormal: header.isGstFormal,
      partyStateCode: header.partyStateCode,
      subtotal: header.subtotal,
      discountTotal: header.discountTotal,
      taxAmount: header.taxAmount,
      totalAmount: header.totalAmount,
      paidAmount: header.paidAmount,
      paymentMode: header.paymentMode,
      documentDate: header.documentDate,
      convertedFromId: header.convertedFromId,
      notes: header.notes,
      createdAt: header.createdAt.toUtc().toIso8601String(),
      updatedAt: header.updatedAt.toUtc().toIso8601String(),
      lines: lines
          .map(
            (line) => SalesDocumentLineDto(
              id: line.id,
              itemId: line.itemId,
              quantity: line.quantity,
              unit: line.unit,
              unitPrice: line.unitPrice,
              marketPrice: line.marketPrice,
              discountAmount: line.discountAmount,
              taxType: line.taxType,
              taxRate: line.taxRate,
              cgstAmount: line.cgstAmount,
              sgstAmount: line.sgstAmount,
              igstAmount: line.igstAmount,
              lineTotal: line.lineTotal,
              sortOrder: line.sortOrder,
              serialNo: line.serialNo,
              batchNo: line.batchNo,
              modelNo: line.modelNo,
              expDate: line.expDate,
              mfgDate: line.mfgDate,
              size: line.size,
              freeQuantity: line.freeQuantity,
              packetCount: line.packetCount,
              batchAllocations: line.batchAllocations,
            ),
          )
          .toList(),
    );
  }
}
