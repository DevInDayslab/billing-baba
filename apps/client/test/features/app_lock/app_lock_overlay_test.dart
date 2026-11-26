import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:billing_baba/features/app_lock/domain/app_lock_state.dart';
import 'package:billing_baba/features/app_lock/presentation/app_lock_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _NeedsSetupLock extends AppLockController {
  String? savedPin;

  @override
  AppLockState build() => const AppLockState(status: AppLockStatus.needsSetup);

  @override
  Future<void> saveLocalPin(String pin) async {
    savedPin = pin;
    state = const AppLockState(status: AppLockStatus.unlocked);
  }
}

/// The caret blinks forever, so advance time instead of `pumpAndSettle`.
Future<void> _advance(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  testWidgets('a passcode can be set from the lock overlay', (tester) async {
    final lock = _NeedsSetupLock();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appLockProvider.overrideWith(() => lock)],
        child: MaterialApp(
          // Same shape as app.dart: the overlay is a sibling of the Navigator.
          builder: (context, child) => Stack(
            fit: StackFit.expand,
            children: [child!, const AppLockOverlay()],
          ),
          home: const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Set passcode'));
    await _advance(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Set app passcode'), findsOneWidget);

    final save = find.widgetWithText(FilledButton, 'Save');
    await tester.enterText(find.byType(TextField), '12');
    await _advance(tester);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    // Extra digits and letters are rejected by the field.
    await tester.enterText(find.byType(TextField), '12a345');
    await _advance(tester);
    await tester.tap(save);
    await _advance(tester);
    await _advance(tester);

    expect(lock.savedPin, '1234');
    expect(find.text('Set passcode on this device'), findsNothing);
  });
}
