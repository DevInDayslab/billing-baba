import 'package:billing_baba/features/business/utils/business_type_value.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('business type value', () {
    test('parse and format round-trip', () {
      const canonical = ['Retail', 'Wholesale'];
      const selected = ['Retail', 'Wholesale'];
      final stored = formatBusinessTypes(selected);
      expect(stored, 'Retail, Wholesale');
      expect(parseBusinessTypes(stored), selected);
      expect(
        businessTypeDropdownItems(canonical, selected),
        canonical,
      );
    });

    test('parse legacy single value', () {
      expect(parseBusinessTypes('Retail'), ['Retail']);
    });

    test('includes unknown stored values in dropdown items', () {
      expect(
        businessTypeDropdownItems(
          const ['Retail'],
          const ['Custom', 'Retail'],
        ),
        const ['Custom', 'Retail'],
      );
    });
  });
}
