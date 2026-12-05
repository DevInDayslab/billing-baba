import 'package:billing_baba/features/settings/application/print_settings_leave_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ProviderContainer container;
  bool? result;

  Future<void> pump(WidgetTester tester) async {
    container = ProviderContainer();
    addTearDown(container.dispose);
    result = null;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  result = await confirmLeavePrintSettings(context),
              child: const Text('leave'),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('no changes: leaves without asking', (tester) async {
    await pump(tester);
    await tester.tap(find.text('leave'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('changes and Cancel: stays, changes kept', (tester) async {
    await pump(tester);
    container.read(printSettingsUnsavedProvider.notifier).set(dirty: true);
    await tester.tap(find.text('leave'));
    await tester.pumpAndSettle();
    expect(find.text('Your changes will be discarded'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
    expect(container.read(printSettingsUnsavedProvider), isTrue);
    expect(container.read(printSettingsDiscardTickProvider), 0);
  });

  testWidgets('changes and OK: leaves and the screen is told to reset', (
    tester,
  ) async {
    await pump(tester);
    container.read(printSettingsUnsavedProvider.notifier).set(dirty: true);
    await tester.tap(find.text('leave'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
    expect(container.read(printSettingsUnsavedProvider), isFalse);
    expect(container.read(printSettingsDiscardTickProvider), 1);
  });
}
