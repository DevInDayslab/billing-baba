import 'package:billing_baba/features/sales/application/sale_line_item_column_visibility_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('item tax is dropped when line tax is disabled', () {
    expect(lineTaxPercentForItem(lineTaxEnabled: false, itemRate: 18), 0);
    expect(lineTaxPercentForItem(lineTaxEnabled: false, itemRate: null), 0);
  });

  test('item tax is kept when line tax is enabled', () {
    expect(lineTaxPercentForItem(lineTaxEnabled: true, itemRate: 18), 18);
    expect(lineTaxPercentForItem(lineTaxEnabled: true, itemRate: null), 0);
  });
}
