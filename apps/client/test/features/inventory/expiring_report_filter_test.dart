import 'package:billing_baba/features/inventory/domain/expiring_stock.dart';
import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

ExpiringStockRow r(String n, int days) => ExpiringStockRow(
  itemId: n,
  itemName: n,
  batchNo: '',
  godownId: 'g',
  qty: 1,
  expDate: DateTime(2026, 12, 7).add(Duration(days: days)),
  daysLeft: days,
  status: classifyExpiry(
    expDate: DateTime(2026, 12, 7).add(Duration(days: days)),
    today: DateTime(2026, 12, 7),
    warnDays: 30,
  ),
);

void main() {
  final rows = [r('exp', -3), r('crit', 5), r('warn', 20), r('ok', 90)];
  List<String> names(ExpiringReportFilter f) =>
      filterExpiringRows(rows, f, warnDays: 30).map((e) => e.itemName).toList();

  test('expired keeps only past-dated batches', () {
    expect(names(ExpiringReportFilter.expired), ['exp']);
  });
  test('within 7 days includes expired-not, only 0..7', () {
    expect(names(ExpiringReportFilter.within7Days), ['crit']);
  });
  test('warning window includes expired and everything up to warnDays', () {
    expect(
      names(ExpiringReportFilter.withinWarnWindow),
      ['exp', 'crit', 'warn'],
    );
  });
  test('all keeps every row with an expiry', () {
    expect(names(ExpiringReportFilter.all), ['exp', 'crit', 'warn', 'ok']);
  });
}
