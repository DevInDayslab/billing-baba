import 'package:billing_baba/features/business/utils/business_category_value.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('business category value', () {
    test('includes unknown stored values in dropdown items', () {
      expect(
        businessCategoryDropdownItems(
          kBusinessCategories,
          'Apparels',
        ),
        ['Apparels', ...kBusinessCategories],
      );
    });

    test('canonical list ends with Others', () {
      expect(kBusinessCategories.last, 'Others');
      expect(kBusinessCategories, isNot(contains('Other')));
    });
  });
}
