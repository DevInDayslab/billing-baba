import 'package:billing_baba/features/settings/application/invoice_template_provider.dart';
import 'package:billing_baba/features/settings/models/invoice_template_choice.dart';
import 'package:billing_baba/features/settings/presentation/common/invoice_template_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTemplate extends InvoiceTemplateNotifier {
  _FakeTemplate(this.initial);

  final InvoiceTemplateChoice initial;
  final saved = <InvoiceTemplateChoice>[];

  @override
  Future<InvoiceTemplateChoice> build() async => initial;

  @override
  Future<void> save(InvoiceTemplateChoice choice) async {
    saved.add(choice);
    state = AsyncData(choice);
  }
}

Future<_FakeTemplate> _pump(
  WidgetTester tester,
  InvoiceTemplateChoice initial,
) async {
  final fake = _FakeTemplate(initial);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [invoiceTemplateProvider.overrideWith(() => fake)],
      child: const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: InvoiceTemplatePicker()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return fake;
}

void main() {
  testWidgets('shows the three templates and saves a new choice', (
    tester,
  ) async {
    final fake = await _pump(tester, const InvoiceTemplateChoice());
    expect(find.text('Standard'), findsOneWidget);
    expect(find.text('GST commercial'), findsOneWidget);
    expect(find.text('Modern'), findsOneWidget);
    expect(find.byKey(const ValueKey('accent-Teal')), findsNothing);

    await tester.tap(find.text('GST commercial'));
    await tester.pumpAndSettle();
    expect(fake.saved.single.id, InvoiceTemplateId.commercial);
  });

  testWidgets('Modern shows accent colours and keeps the template', (
    tester,
  ) async {
    final fake = await _pump(
      tester,
      const InvoiceTemplateChoice(id: InvoiceTemplateId.modern),
    );
    await tester.tap(find.byKey(const ValueKey('accent-Teal')));
    await tester.pumpAndSettle();
    expect(
      fake.saved.single,
      const InvoiceTemplateChoice(
        id: InvoiceTemplateId.modern,
        accentHex: '#0f766e',
      ),
    );
  });
}
