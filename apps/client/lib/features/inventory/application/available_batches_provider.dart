import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/inventory/data/stock_batch_local_data_source.dart';
import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Batches of one item that still have stock, earliest expiry first.
///
/// Derived from finalized documents each time it is read, so it reflects
/// sales saved moments ago. Empty when no business is open.
final availableBatchesProvider = FutureProvider.autoDispose
    .family<List<StockBatch>, String>((ref, itemId) async {
      final businessId = ref.watch(currentBusinessProvider)?.id ?? '';
      if (businessId.isEmpty) return const [];
      final db = ref.watch(appDatabaseProvider);
      final batches = await StockBatchLocalDataSource(
        db,
      ).loadBatches(businessId: businessId, itemId: itemId);
      return batches..sort((a, b) {
        final ae = a.identity.expDate;
        final be = b.identity.expDate;
        if (ae == null && be == null) return 0;
        if (ae == null) return 1;
        if (be == null) return -1;
        return ae.compareTo(be);
      });
    });
