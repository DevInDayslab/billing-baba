import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/sales/sales_constants.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Bumped after sale create/edit/finalize so item pickers refetch last prices.
final saleUnitPriceHistoryRefreshProvider =
    NotifierProvider<SaleUnitPriceHistoryRefreshNotifier, int>(
      SaleUnitPriceHistoryRefreshNotifier.new,
    );

class SaleUnitPriceHistoryRefreshNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

/// Last up to five sale unit prices for [itemId] from local finalized sale lines.
///
/// Offline-first: matches [purchase_unit_price_history_provider] — does not call the API.
// Provider.family's family type is not publicly exported by Riverpod.
// ignore: specify_nonobvious_property_types
final saleUnitPriceHistoryProvider = FutureProvider.autoDispose
    .family<List<double>, String>((ref, itemId) async {
      ref.watch(saleUnitPriceHistoryRefreshProvider);

      if (itemId.trim().isEmpty) return const [];

      final businessId = ref.watch(currentBusinessProvider)?.id;
      if (businessId == null || businessId.isEmpty) return const [];

      final db = ref.watch(appDatabaseProvider);
      final saleTypes = SalesConstants.saleUnitPriceHistoryDocumentTypes
          .map((t) => "'$t'")
          .join(', ');
      final rows = await db
          .customSelect(
            '''
SELECT l.unit_price AS price
FROM sales_document_lines_local AS l
INNER JOIN sales_documents_local AS d ON d.id = l.sales_document_id
INNER JOIN (
  SELECT l2.sales_document_id, MAX(l2.created_at) AS max_created_at
  FROM sales_document_lines_local AS l2
  INNER JOIN sales_documents_local AS d2 ON d2.id = l2.sales_document_id
  WHERE l2.business_id = ?1
    AND l2.item_id = ?2
    AND l2.is_deleted = 0
    AND d2.is_deleted = 0
    AND d2.status = 'finalized'
    AND d2.document_type IN ($saleTypes)
  GROUP BY l2.sales_document_id
) AS latest
  ON latest.sales_document_id = l.sales_document_id
  AND latest.max_created_at = l.created_at
WHERE l.business_id = ?1
  AND l.item_id = ?2
  AND l.is_deleted = 0
  AND d.is_deleted = 0
  AND d.status = 'finalized'
  AND d.document_type IN ($saleTypes)
ORDER BY d.document_date DESC, l.created_at DESC
LIMIT 5
''',
            variables: [
              Variable<String>(businessId),
              Variable<String>(itemId),
            ],
            readsFrom: {
              db.salesDocumentLinesLocal,
              db.salesDocumentsLocal,
            },
          )
          .get();

      return [
        for (final row in rows)
          double.tryParse(row.read<String>('price')) ?? 0,
      ].where((p) => p > 0).toList();
    });

void bumpSaleUnitPriceHistoryCache(Ref ref) {
  ref.read(saleUnitPriceHistoryRefreshProvider.notifier).bump();
}
