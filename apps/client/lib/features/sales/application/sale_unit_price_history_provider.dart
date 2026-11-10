import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Last up to five sale unit prices for [itemId] from local finalized sale lines.
///
/// Offline-first: matches [purchaseUnitPriceHistoryProvider] — does not call the API.
final saleUnitPriceHistoryProvider =
    FutureProvider.family<List<double>, String>((ref, itemId) async {
      if (itemId.trim().isEmpty) return const [];

      final businessId = ref.watch(currentBusinessProvider)?.id;
      if (businessId == null || businessId.isEmpty) return const [];

      final db = ref.watch(appDatabaseProvider);
      final rows = await db
          .customSelect(
            '''
SELECT l.unit_price AS price
FROM sales_document_lines_local AS l
INNER JOIN sales_documents_local AS d ON d.id = l.sales_document_id
WHERE l.business_id = ?1
  AND l.item_id = ?2
  AND l.is_deleted = 0
  AND d.is_deleted = 0
  AND d.status = 'finalized'
  AND d.document_type NOT IN ('sales_return')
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
