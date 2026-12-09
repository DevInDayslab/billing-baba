import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/features/inventory/data/stock_batch_local_data_source.dart';
import 'package:billing_baba/features/inventory/domain/expiring_stock.dart';
import 'package:drift/drift.dart';

/// Loads the batches that are expired or about to expire, with item names.
/// Shared by the dashboard card and the Expiring Stock report.
class ExpiringStockLoader {
  ExpiringStockLoader(this._db) : _batches = StockBatchLocalDataSource(_db);

  final AppDatabase _db;
  final StockBatchLocalDataSource _batches;

  Future<List<ExpiringStockRow>> load({
    required String businessId,
    required int warnDays,
    DateTime? today,
  }) async {
    final batches = await _batches.loadBatches(businessId: businessId);
    if (batches.isEmpty) return const [];

    final items =
        await (_db.selectOnly(_db.itemsLocal)
              ..addColumns([_db.itemsLocal.id, _db.itemsLocal.name])
              ..where(
                _db.itemsLocal.businessId.equals(businessId) &
                    _db.itemsLocal.isDeleted.equals(false),
              ))
            .get();
    final names = {
      for (final row in items)
        row.read(_db.itemsLocal.id)!: row.read(_db.itemsLocal.name)!,
    };

    return buildExpiringRows(
      batches: batches,
      itemNames: names,
      today: today ?? DateTime.now(),
      warnDays: warnDays,
    );
  }
}
