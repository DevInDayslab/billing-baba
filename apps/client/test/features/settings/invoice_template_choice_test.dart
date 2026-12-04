import 'package:billing_baba/features/settings/models/invoice_template_choice.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('round trip keeps the template and accent', () {
    const choice = InvoiceTemplateChoice(
      id: InvoiceTemplateId.modern,
      accentHex: '#0f766e',
    );
    final json = choice.toJson();
    expect(json, {'id': 'modern', 'accent': '#0f766e'});
    expect(InvoiceTemplateChoice.fromJson(json), choice);
  });

  test('missing or unknown template means standard', () {
    expect(
      InvoiceTemplateChoice.fromJson(null).id,
      InvoiceTemplateId.standard,
    );
    expect(
      InvoiceTemplateChoice.fromJson(const {'id': 'fancy'}).id,
      InvoiceTemplateId.standard,
    );
    expect(
      InvoiceTemplateChoice.fromJson(const {'id': 'commercial'}).id,
      InvoiceTemplateId.commercial,
    );
  });

  test('an invalid accent is dropped', () {
    final c = InvoiceTemplateChoice.fromJson(const {
      'id': 'modern',
      'accent': 'blue',
    });
    expect(c.accentHex, isNull);
    expect(c.toJson(), {'id': 'modern'});
  });

  test('accent list matches the WhatsApp colours', () {
    expect(kTemplateAccents['Navy'], '#1e3a8a');
    expect(kTemplateAccents['Teal'], '#0f766e');
    expect(
      kTemplateAccents.values.every(
        (h) => RegExp(r'^#[0-9a-f]{6}$').hasMatch(h),
      ),
      isTrue,
    );
  });
}
