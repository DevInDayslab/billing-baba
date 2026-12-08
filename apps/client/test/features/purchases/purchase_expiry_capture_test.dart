import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/purchases/application/add_purchase_form_provider.dart';
import 'package:billing_baba/features/purchases/presentation/desktop/widgets/purchase_line_items_table.dart';
import 'package:billing_baba/features/settings/application/expiry_tracking_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuth extends Auth {
  @override
  AuthState build() => const AuthState(status: AuthStatus.unauthenticated);
}

Future<void> _pump(WidgetTester tester, {required bool enabled}) async {
  tester.view.physicalSize = const Size(1800, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith(_FakeAuth.new),
        expiryTrackingEnabledProvider.overrideWithValue(enabled),
      ],
      child: const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: PurchaseLineItemsTable())),
      ),
    ),
  );
  await tester.pump();
}

/// The form provider schedules timers; dispose the tree and let them fire.
Future<void> _drain(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

void main() {
  setUpAll(() => dotenv.loadFromString(envString: 'APP_ENV=test'));

  testWidgets('shows Batch No. and Exp. Date columns when tracking is on', (
    tester,
  ) async {
    await _pump(tester, enabled: true);
    expect(find.text('BATCH NO.'), findsOneWidget);
    expect(find.text('EXP. DATE'), findsOneWidget);
    await _drain(tester);
  });

  testWidgets('hides the columns when tracking is off', (tester) async {
    await _pump(tester, enabled: false);
    expect(find.text('ITEM'), findsOneWidget);
    expect(find.text('BATCH NO.'), findsNothing);
    expect(find.text('EXP. DATE'), findsNothing);
    await _drain(tester);
  });

  testWidgets('typing batch and expiry updates the line item', (tester) async {
    await _pump(tester, enabled: true);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PurchaseLineItemsTable)),
    );
    await tester.enterText(find.widgetWithText(TextField, '').first, '');
    await tester.enterText(find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == 'Batch',
    ).first, 'B-9');
    await tester.enterText(find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == 'dd/mm/yyyy',
    ).first, '31032027');
    final line = container.read(addPurchaseFormProvider()).items.first;
    expect(line.batchNo, 'B-9');
    expect(line.expDate, DateTime(2027, 3, 31));
    await _drain(tester);
  });
}
