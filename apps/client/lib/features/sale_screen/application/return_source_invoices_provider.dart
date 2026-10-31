import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/sale_screen/application/sale_return_party_resolver.dart';
import 'package:billing_baba/features/sale_screen/models/return_source_invoice.dart';
import 'package:billing_baba/features/sales/application/sales_service.dart';
import 'package:billing_baba/features/sales/data/sales_local_data_source.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/features/sales/models/requests/sales_requests.dart';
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

  try {
    final service = await ref.watch(salesServiceProvider.future);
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

    for (final documentType in SalesLocalDataSource.returnSourceDocumentTypes) {
      for (final queryPartyId in partyIds) {
        final page = await service.fetchInvoicesPage(
          SalesDocumentListQuery(
            page: 1,
            limit: trimmedSearch.isNotEmpty ? 20 : 5,
            documentType: documentType,
            status: 'finalized',
            partyId: queryPartyId,
            from: from,
            to: to,
            q: trimmedSearch.isEmpty ? null : trimmedSearch,
          ),
          remoteOnly: true,
        );
        for (final invoice in page.items) {
          if (mergedById.containsKey(invoice.id)) continue;
          try {
            mergedById[invoice.id] = await service.fetchDocument(invoice.id);
          } on Object {
            continue;
          }
        }
      }
    }
  } on Object {
    // Offline: local list only.
  }

  final sorted = mergedById.values.toList()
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
    final q = invoiceSearch.trim().toLowerCase();
    sorted.retainWhere(
      (doc) => (doc.documentNumber ?? '').toLowerCase().contains(q),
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
        ),
      )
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
    return await service.fetchDocument(documentId);
  } on Object {
    return null;
  }
}
