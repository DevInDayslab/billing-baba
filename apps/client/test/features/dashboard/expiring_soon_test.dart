import 'package:billing_baba/features/dashboard/models/dashboard_model.dart';
import 'package:billing_baba/features/dashboard/models/dashboard_side_widget.dart';
import 'package:billing_baba/features/dashboard/presentation/desktop/widgets/dashboard_side_widget_cards.dart';
import 'package:billing_baba/features/inventory/domain/expiring_stock.dart';
import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:billing_baba/shared/layout/dashboard_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ExpiringStockRow row(String name, int days, ExpiryStatus status) =>
    ExpiringStockRow(
      itemId: name,
      itemName: name,
      batchNo: 'B-$name',
      godownId: 'g',
      qty: 4,
      expDate: DateTime(2026, 12, 7).add(Duration(days: days)),
      daysLeft: days,
      status: status,
    );

Widget host(Widget child) => MaterialApp(
  home: Scaffold(
    body: DashboardLayoutScope(
      metrics: DashboardLayout.metricsFrom(
        const BoxConstraints.tightFor(width: 1440, height: 900),
      ),
      child: SizedBox(width: 360, child: child),
    ),
  ),
);

void main() {
  const base = DashboardInventoryModel(
    totalStockValue: 10,
    lowStockCount: 0,
    negativeStockCount: 0,
    lowStockItems: [],
  );

  test('inventory model defaults to no expiring rows', () {
    expect(base.expiringItems, isEmpty);
    expect(base.expiringCount, 0);
  });

  test('withExpiring attaches rows and keeps the other fields', () {
    final next = base.withExpiring([row('A', -2, ExpiryStatus.expired)]);
    expect(next.expiringCount, 1);
    expect(next.expiringItems.single.itemName, 'A');
    expect(next.totalStockValue, 10);
  });

  test('expiringSoon widget id round-trips and has its label', () {
    expect(
      DashboardSideWidget.fromId('expiringSoon'),
      DashboardSideWidget.expiringSoon,
    );
    expect(DashboardSideWidget.expiringSoon.label, 'Expiring Soon');
  });

  testWidgets('card shows the top 3 rows only', (tester) async {
    final inv = base.withExpiring([
      row('One', -1, ExpiryStatus.expired),
      row('Two', 3, ExpiryStatus.critical),
      row('Three', 20, ExpiryStatus.warning),
      row('Four', 25, ExpiryStatus.warning),
    ]);
    await tester.pumpWidget(
      host(DashboardExpiringSoonSideWidget(inventory: inv)),
    );
    expect(find.text('Expiring Soon'), findsOneWidget);
    expect(find.text('One'), findsOneWidget);
    expect(find.text('Three'), findsOneWidget);
    expect(find.text('Four'), findsNothing);
    expect(find.text('Expired'), findsOneWidget);
    expect(find.text('3d'), findsOneWidget);
  });

  testWidgets('card shows the empty state', (tester) async {
    await tester.pumpWidget(
      host(const DashboardExpiringSoonSideWidget(inventory: base)),
    );
    expect(find.text('Nothing expiring soon'), findsOneWidget);
  });
}
