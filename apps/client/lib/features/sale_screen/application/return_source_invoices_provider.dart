import 'dart:async';

import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/sale_screen/application/return_source_invoice_search.dart';
import 'package:billing_baba/features/sale_screen/application/sale_return_party_resolver.dart';
import 'package:billing_baba/features/sale_screen/models/return_source_invoice.dart';
import 'package:billing_baba/features/sales/application/sales_service.dart';
import 'package:billing_baba/features/sales/data/sales_local_data_source.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/features/sales/models/requests/sales_requests.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_model.dart';
import 'package:billing_baba/shared/utils/date_time_utils.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'return_source_invoices_provider.g.dart';

@Riverpod(keepAlive: true)
Future<List<ReturnSourceInvoice>> returnSourceInvoices(
  Ref ref, {
  required String partyId,
  DateTime? browseDate,
  String invoiceSearch = '',
}) async {
  final businessId = ref.watch(currentBusinessProvider)?.id;
  if (businessId == null || businessId.isEmpty || partyId.isEmpty) {
    return const [];
  }

  final partyIds = returnSourcePartyIdsForQuery(
    businessId: businessId,
    primaryPartyId: partyId,
  );
  final includeWalkInNullParty = isWalkInReturnSourceParty(
    businessId: businessId,
    partyId: partyId,
  );

  final inventory = ref.watch(inventoryItemListProvider);
  final itemNamesById = {for (final item in inventory) item.id: item.name};
  final itemBarcodesById = {
    for (final item in inventory)
      item.id: item.barcode?.trim().isNotEmpty == true
          ? item.barcode!.trim()
          : item.id,
  };

  final local = SalesLocalDataSource(ref.watch(appDatabaseProvider));
  final localDocs = await local.listReturnSourceInvoices(
    businessId: businessId,
    partyIds: partyIds,
    includeWalkInNullParty: includeWalkInNullParty,
    onDate: browseDate,
    invoiceQuery: invoiceSearch,
  );

  final mergedById = <String, SalesDocumentDto>{
    for (final doc in localDocs) doc.id: doc,
  };

  final localList = _toReturnSourceInvoices(
    mergedById.values.toList(),
    itemNamesById: itemNamesById,
    itemBarcodesById: itemBarcodesById,
    browseDate: browseDate,
    invoiceSearch: invoiceSearch,
  );

  if (localList.isNotEmpty) {
    unawaited(
      _refreshReturnSourceInvoicesFromRemote(
        ref,
        businessId: businessId,
        partyIds: partyIds,
        browseDate: browseDate,
        invoiceSearch: invoiceSearch,
        knownIds: mergedById.keys.toSet(),
      ),
    );
    return localList;
  }

  try {
    final added = await _mergeRemoteReturnSourceInvoices(
      ref,
      businessId: businessId,
      local: local,
      mergedById: mergedById,
      partyIds: partyIds,
      browseDate: browseDate,
      invoiceSearch: invoiceSearch,
    );
    mergedById.addAll(added);
  } on Object {
    // Offline: empty local list.
  }

  return _toReturnSourceInvoices(
    mergedById.values.toList(),
    itemNamesById: itemNamesById,
    itemBarcodesById: itemBarcodesById,
    browseDate: browseDate,
    invoiceSearch: invoiceSearch,
  );
}

Future<void> _refreshReturnSourceInvoicesFromRemote(
  Ref ref, {
  required String businessId,
  required List<String> partyIds,
  required DateTime? browseDate,
  required String invoiceSearch,
  required Set<String> knownIds,
}) async {
  try {
    final local = SalesLocalDataSource(ref.read(appDatabaseProvider));
    final mergedById = <String, SalesDocumentDto>{};
    final added = await _mergeRemoteReturnSourceInvoices(
      ref,
      businessId: businessId,
      local: local,
      mergedById: mergedById,
      partyIds: partyIds,
      browseDate: browseDate,
      invoiceSearch: invoiceSearch,
    );
    if (!ref.mounted) return;
    final newIds = added.keys.where((id) => !knownIds.contains(id)).toList();
    if (newIds.isNotEmpty) {
      ref.invalidateSelf();
    }
  } on Object {
    // Keep showing local list.
  }
}

Future<Map<String, SalesDocumentDto>> _mergeRemoteReturnSourceInvoices(
  Ref ref, {
  required String businessId,
  required SalesLocalDataSource local,
  required Map<String, SalesDocumentDto> mergedById,
  required List<String> partyIds,
  required DateTime? browseDate,
  required String invoiceSearch,
}) async {
  final service = await ref.read(salesServiceProvider.future);
  if (!ref.mounted) return const {};

  final trimmedSearch = invoiceSearch.trim();
  final from = browseDate == null
      ? null
      : DateTimeUtils.toApiIso(
          DateTime(browseDate.year, browseDate.month, browseDate.day),
        );
  final to = browseDate == null
      ? null
      : DateTimeUtils.toApiIso(
          DateTime(
            browseDate.year,
            browseDate.month,
            browseDate.day,
            23,
            59,
            59,
          ),
        );

  final pageFutures = <Future<PaginatedSaleInvoices>>[];
  for (final documentType in SalesLocalDataSource.returnSourceDocumentTypes) {
    for (final queryPartyId in partyIds) {
      pageFutures.add(
        service.fetchInvoicesPage(
          SalesDocumentListQuery(
            limit: trimmedSearch.isNotEmpty ? 20 : 5,
            documentType: documentType,
            status: 'finalized',
            partyId: queryPartyId,
            from: from,
            to: to,
            q: trimmedSearch.isEmpty ? null : trimmedSearch,
          ),
          remoteOnly: true,
        ),
      );
    }
  }

  final pages = await Future.wait(pageFutures);
  final remoteIds = <String>{};
  for (final page in pages) {
    for (final invoice in page.items) {
      if (mergedById.containsKey(invoice.id) || !remoteIds.add(invoice.id)) {
        continue;
      }
    }
  }

  if (remoteIds.isEmpty) return const {};

  final resolved = await Future.wait(
    remoteIds.map((id) async {
      try {
        return await service.fetchDocument(id);
      } on Object {
        return null;
      }
    }),
  );

  final added = <String, SalesDocumentDto>{};
  for (final doc in resolved.whereType<SalesDocumentDto>()) {
    if (doc.lines.isEmpty) continue;
    await local.cacheFinalizedSalesDocument(businessId: businessId, dto: doc);
    added[doc.id] = doc;
  }
  return added;
}

List<ReturnSourceInvoice> _toReturnSourceInvoices(
  List<SalesDocumentDto> docs, {
  required Map<String, String> itemNamesById,
  required Map<String, String> itemBarcodesById,
  required DateTime? browseDate,
  required String invoiceSearch,
}) {
  final sorted = docs.toList()
    ..sort((a, b) {
      final aDate = DateTimeUtils.parseApiDateTime(a.documentDate);
      final bDate = DateTimeUtils.parseApiDateTime(b.documentDate);
      return bDate.compareTo(aDate);
    });

  if (browseDate != null) {
    sorted.retainWhere((doc) {
      final docDate = DateTimeUtils.parseApiDateTime(doc.documentDate);
      return docDate.year == browseDate.year &&
          docDate.month == browseDate.month &&
          docDate.day == browseDate.day;
    });
  }

  if (invoiceSearch.trim().isNotEmpty) {
    sorted.retainWhere(
      (doc) => returnSourceInvoiceMatchesSearch(
        doc,
        query: invoiceSearch,
        itemNamesById: itemNamesById,
        itemBarcodesById: itemBarcodesById,
      ),
    );
  }

  final isSearch = invoiceSearch.trim().isNotEmpty;
  final cap = isSearch ? 20 : 5;
  final capped = sorted.take(cap).toList();

  return capped
      .map(
        (dto) => ReturnSourceInvoice.fromDto(
          dto,
          itemNamesById: itemNamesById,
          linesForDisplay: returnSourceInvoiceLinesForDisplay(
            dto,
            query: invoiceSearch,
            itemNamesById: itemNamesById,
            itemBarcodesById: itemBarcodesById,
          ),
        ),
      )
      .where((invoice) => invoice.lines.isNotEmpty)
      .toList();
}

@Riverpod(keepAlive: true)
Future<List<SalesDocumentDto>> returnSourcePriorReturns(
  Ref ref, {
  required String sourceDocumentId,
}) async {
  final businessId = ref.watch(currentBusinessProvider)?.id;
  if (businessId == null || businessId.isEmpty || sourceDocumentId.isEmpty) {
    return const [];
  }
  final local = SalesLocalDataSource(ref.watch(appDatabaseProvider));
  return local.listFinalizedReturnsForSource(
    businessId: businessId,
    sourceDocumentId: sourceDocumentId,
  );
}

@Riverpod(keepAlive: true)
Future<SalesDocumentDto?> returnSourceDocument(
  Ref ref, {
  required String documentId,
}) async {
  if (documentId.isEmpty) return null;
  final local = SalesLocalDataSource(ref.watch(appDatabaseProvider));
  final cached = await local.getDocument(documentId);
  if (cached != null) return cached;

  try {
    final service = await ref.watch(salesServiceProvider.future);
    final remote = await service.fetchDocument(documentId);
    final businessId = ref.read(currentBusinessProvider)?.id;
    if (businessId != null &&
        businessId.isNotEmpty &&
        remote.lines.isNotEmpty) {
      await local.cacheFinalizedSalesDocument(
        businessId: businessId,
        dto: remote,
      );
    }
    return remote;
  } on Object {
    return null;
  }
}
