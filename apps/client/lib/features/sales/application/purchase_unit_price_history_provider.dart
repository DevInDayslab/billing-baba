import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Bumped after purchase create/edit so pickers refetch last purchase prices.
final purchaseUnitPriceHistoryRefreshProvider =
    NotifierProvider<PurchaseUnitPriceHistoryRefreshNotifier, int>(
      PurchaseUnitPriceHistoryRefreshNotifier.new,
    );

class PurchaseUnitPriceHistoryRefreshNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

/// Last up to five purchase unit prices for [itemId] from local purchase bills.
// Provider.family's family type is not publicly exported by Riverpod.
// ignore: specify_nonobvious_property_types
final purchaseUnitPriceHistoryProvider = FutureProvider.autoDispose
    .family<List<double>, String>((ref, itemId) async {
      ref.watch(purchaseUnitPriceHistoryRefreshProvider);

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
  AND d.status = 'finalized'
  AND d.document_type = 'purchase_bill'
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
        for (final row in rows) double.tryParse(row.read<String>('price')) ?? 0,
      ].where((p) => p > 0).toList();
    });

void bumpPurchaseUnitPriceHistoryCache(Ref ref) {
  ref.read(purchaseUnitPriceHistoryRefreshProvider.notifier).bump();
}
