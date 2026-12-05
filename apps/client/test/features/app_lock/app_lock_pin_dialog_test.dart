import 'package:billing_baba/features/settings/presentation/desktop/widgets/general_settings_passcode_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The caret blinks forever, so advance time instead of `pumpAndSettle`.
Future<void> _advance(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  testWidgets('PIN dialog enables Save only for four digits', (tester) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showGeneralPasscodeSetupDialog(context);
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await _advance(tester);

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

    expect(result, '1234');
  });
}
