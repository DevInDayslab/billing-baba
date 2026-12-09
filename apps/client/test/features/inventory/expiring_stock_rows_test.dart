import 'package:billing_baba/features/inventory/domain/expiring_stock.dart';
import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

StockBatch _b(
  String item,
  String no,
  DateTime? exp,
  double qty, {
  String godown = 'g1',
}) => StockBatch(
  identity: BatchIdentity(
    itemId: item,
    godownId: godown,
    batchNo: no,
    expDate: exp,
  ),
  qtyRemaining: qty,
);

void main() {
  final today = DateTime(2026, 12, 7, 18);
  const names = {'i1': 'Syrup', 'i2': 'Tablet', 'i3': 'Cream'};

  List<ExpiringStockRow> rows(List<StockBatch> batches, {int warn = 30}) =>
      buildExpiringRows(
        batches: batches,
        itemNames: names,
        today: today,
        warnDays: warn,
      );

  test('only batches with an expiry inside the window are listed', () {
    final out = rows([
      _b('i1', 'A', DateTime(2026, 12, 20), 5),
      _b('i2', 'B', DateTime(2027, 6, 1), 5),
      _b('i3', 'C', null, 5),
    ]);
    expect(out.map((r) => r.batchNo), ['A']);
  });

  test('expired batches come first, then soonest expiry', () {
    final out = rows([
      _b('i1', 'LATE', DateTime(2027, 1, 5), 1),
      _b('i2', 'SOON', DateTime(2026, 12, 9), 1),
      _b('i3', 'GONE', DateTime(2026, 11, 20), 1),
    ]);
    expect(out.map((r) => r.batchNo), ['GONE', 'SOON', 'LATE']);
    expect(out.first.status, ExpiryStatus.expired);
    expect(out.first.daysLeft, lessThan(0));
    expect(out[1].status, ExpiryStatus.critical);
    expect(out[2].status, ExpiryStatus.warning);
  });

  test('a batch expiring today is included and critical', () {
    final out = rows([_b('i1', 'T', DateTime(2026, 12, 7), 2)]);
    expect(out.single.daysLeft, 0);
    expect(out.single.status, ExpiryStatus.critical);
  });

  test('window edge: warnDays inclusive, one day more excluded', () {
    expect(rows([_b('i1', 'E', DateTime(2027, 1, 6), 1)]), hasLength(1));
    expect(rows([_b('i1', 'E', DateTime(2027, 1, 7), 1)]), isEmpty);
  });

  test('empty or negative stock is skipped', () {
    final out = rows([
      _b('i1', 'Z', DateTime(2026, 12, 8), 0),
      _b('i2', 'N', DateTime(2026, 12, 8), -3),
    ]);
    expect(out, isEmpty);
  });

  test('unknown items get a placeholder name and ties sort by name', () {
    final out = rows([
      _b('zzz', 'X', DateTime(2026, 12, 10), 1),
      _b('i2', 'Y', DateTime(2026, 12, 10), 1),
      _b('i1', 'W', DateTime(2026, 12, 10), 1),
    ]);
    expect(out.map((r) => r.itemName), ['Syrup', 'Tablet', 'Unknown item']);
  });

  test('counts by status for the report filters', () {
    final out = rows([
      _b('i1', 'a', DateTime(2026, 12, 1), 1),
      _b('i2', 'b', DateTime(2026, 12, 9), 1),
      _b('i3', 'c', DateTime(2026, 12, 30), 1),
    ]);
    expect(out.where((r) => r.status == ExpiryStatus.expired), hasLength(1));
    expect(out.where((r) => r.status == ExpiryStatus.critical), hasLength(1));
    expect(out.where((r) => r.status == ExpiryStatus.warning), hasLength(1));
  });
}
