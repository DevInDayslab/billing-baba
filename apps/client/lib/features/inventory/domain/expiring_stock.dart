import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';

/// One batch that is expired or expires within the warning window.
class ExpiringStockRow {
  const ExpiringStockRow({
    required this.itemId,
    required this.itemName,
    required this.batchNo,
    required this.godownId,
    required this.qty,
    required this.expDate,
    required this.daysLeft,
    required this.status,
  });

  final String itemId;
  final String itemName;
  final String batchNo;
  final String godownId;
  final double qty;
  final DateTime expDate;

  /// Negative once expired; 0 on the expiry day itself.
  final int daysLeft;
  final ExpiryStatus status;
}

/// Batches that are expired or expire within [warnDays], expired first and
/// then soonest expiry. Batches with no expiry or no stock never appear.
List<ExpiringStockRow> buildExpiringRows({
  required List<StockBatch> batches,
  required Map<String, String> itemNames,
  required DateTime today,
  required int warnDays,
}) {
  final rows = <ExpiringStockRow>[];
  for (final batch in batches) {
    final exp = batch.identity.expDate;
    if (exp == null || batch.qtyRemaining <= 0) continue;
    final days = daysLeft(exp, today)!;
    if (days > warnDays) continue;
    rows.add(
      ExpiringStockRow(
        itemId: batch.identity.itemId,
        itemName: itemNames[batch.identity.itemId] ?? 'Unknown item',
        batchNo: batch.identity.batchNo,
        godownId: batch.identity.godownId,
        qty: batch.qtyRemaining,
        expDate: exp,
        daysLeft: days,
        status: classifyExpiry(expDate: exp, today: today, warnDays: warnDays),
      ),
    );
  }
  rows.sort((a, b) {
    final byDate = a.expDate.compareTo(b.expDate);
    if (byDate != 0) return byDate;
    return a.itemName.toLowerCase().compareTo(b.itemName.toLowerCase());
  });
  return rows;
}

/// Filters offered by the Expiring Stock report.
enum ExpiringReportFilter {
  expired('Expired'),
  within7Days('Within 7 days'),
  withinWarnWindow('Within warning window'),
  all('All with expiry');

  const ExpiringReportFilter(this.label);

  final String label;
}

List<ExpiringStockRow> filterExpiringRows(
  List<ExpiringStockRow> rows,
  ExpiringReportFilter filter, {
  required int warnDays,
}) {
  bool keep(ExpiringStockRow row) => switch (filter) {
    ExpiringReportFilter.expired => row.daysLeft < 0,
    ExpiringReportFilter.within7Days => row.daysLeft >= 0 && row.daysLeft <= 7,
    ExpiringReportFilter.withinWarnWindow => row.daysLeft <= warnDays,
    ExpiringReportFilter.all => true,
  };
  return rows.where(keep).toList();
}
