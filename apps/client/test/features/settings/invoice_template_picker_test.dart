import 'package:billing_baba/features/settings/models/invoice_template_choice.dart';
import 'package:billing_baba/features/settings/presentation/common/invoice_template_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<List<InvoiceTemplateChoice>> _pump(
  WidgetTester tester,
  InvoiceTemplateChoice value,
) async {
  final changes = <InvoiceTemplateChoice>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: InvoiceTemplatePicker(value: value, onChanged: changes.add),
        ),
      ),
    ),
  );
  return changes;
}

void main() {
  testWidgets('shows the three templates and reports a new choice', (
    tester,
  ) async {
    final changes = await _pump(tester, const InvoiceTemplateChoice());
    expect(find.text('Standard'), findsOneWidget);
    expect(find.text('GST commercial'), findsOneWidget);
    expect(find.text('Modern'), findsOneWidget);
    expect(find.byKey(const ValueKey('accent-Teal')), findsNothing);

    await tester.tap(find.text('GST commercial'));
    expect(changes.single.id, InvoiceTemplateId.commercial);
  });

  testWidgets('Modern shows accent colours and reports the colour', (
    tester,
  ) async {
    final changes = await _pump(
      tester,
      const InvoiceTemplateChoice(id: InvoiceTemplateId.modern),
    );
    await tester.tap(find.byKey(const ValueKey('accent-Teal')));
    expect(
      changes.single,
      const InvoiceTemplateChoice(
        id: InvoiceTemplateId.modern,
        accentHex: '#0f766e',
      ),
    );
  });
}
