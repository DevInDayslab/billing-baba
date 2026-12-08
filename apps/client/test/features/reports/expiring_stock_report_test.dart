import 'package:billing_baba/features/inventory/domain/expiring_stock.dart';
import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:billing_baba/features/reports/application/expiring_stock_report_provider.dart';
import 'package:billing_baba/features/reports/presentation/desktop/widgets/item_stock/expiring_stock_report_content.dart';
import 'package:billing_baba/features/settings/application/expiry_tracking_provider.dart';
import 'package:billing_baba/features/settings/models/expiry_tracking_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ExpiringStockRow row(String n, int days) {
  final exp = DateTime(2026, 12, 7).add(Duration(days: days));
  return ExpiringStockRow(
    itemId: n,
    itemName: n,
    batchNo: 'B-$n',
    godownId: 'g',
    qty: 3,
    expDate: exp,
    daysLeft: days,
    status: classifyExpiry(
      expDate: exp,
      today: DateTime(2026, 12, 7),
      warnDays: 30,
    ),
  );
}

Widget host({required bool enabled}) => ProviderScope(
  overrides: [
    expiryTrackingEnabledProvider.overrideWithValue(enabled),
    expiringReportWarnDaysProvider.overrideWithValue(30),
    expiringStockReportProvider.overrideWith(
      (ref) async => [row('Old', -2), row('Soon', 5), row('Later', 90)],
    ),
  ],
  child: const MaterialApp(
    home: Scaffold(body: ExpiringStockReportContent()),
  ),
);

void main() {
  testWidgets('lists the default window and switches filters', (tester) async {
    await tester.pumpWidget(host(enabled: true));
    await tester.pumpAndSettle();
    expect(find.text('Old'), findsOneWidget);
    expect(find.text('Soon'), findsOneWidget);
    expect(find.text('Later'), findsNothing);

    await tester.tap(find.text('All with expiry'));
    await tester.pumpAndSettle();
    expect(find.text('Later'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Expired'));
    await tester.pumpAndSettle();
    expect(find.text('Old'), findsOneWidget);
    expect(find.text('Soon'), findsNothing);
  });

  testWidgets('explains itself when expiry tracking is off', (tester) async {
    await tester.pumpWidget(host(enabled: false));
    await tester.pumpAndSettle();
    expect(find.textContaining('Track expiry dates'), findsOneWidget);
    expect(find.text('Soon'), findsNothing);
  });

  test('settings model import is exercised', () {
    expect(ExpiryTrackingSettings.defaults.warnDays, 30);
  });
}
