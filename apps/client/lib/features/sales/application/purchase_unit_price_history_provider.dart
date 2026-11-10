import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Last up to five purchase unit prices for [itemId] from local purchase bills.
final purchaseUnitPriceHistoryProvider =
    FutureProvider.family<List<double>, String>((ref, itemId) async {
      if (itemId.trim().isEmpty) return const [];

      final businessId = ref.watch(currentBusinessProvider)?.id;
      if (businessId == null || businessId.isEmpty) return const [];

      final db = ref.watch(appDatabaseProvider);
      final rows = await db
          .customSelect(
            '''
SELECT l.unit_price AS price
FROM purchase_document_lines_local AS l
INNER JOIN purchase_documents_local AS d ON d.id = l.purchase_document_id
WHERE l.business_id = ?1
  AND l.item_id = ?2
  AND l.is_deleted = 0
  AND d.is_deleted = 0
ORDER BY d.document_date DESC, l.created_at DESC
LIMIT 5
''',
            variables: [
              Variable<String>(businessId),
              Variable<String>(itemId),
            ],
            readsFrom: {
              db.purchaseDocumentLinesLocal,
              db.purchaseDocumentsLocal,
            },
          )
          .get();

      return [
        for (final row in rows)
          double.tryParse(row.read<String>('price')) ?? 0,
      ].where((p) => p > 0).toList();
    });
