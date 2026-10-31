import 'package:billing_baba/features/sales/models/sale_invoice_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SaleScreenWindowMode', () {
    test('defaults to work area when storage value is missing', () {
      expect(
        SaleScreenWindowMode.fromStorage(null),
        SaleScreenWindowMode.workArea,
      );
    });

    test('round-trips storage names', () {
      for (final mode in SaleScreenWindowMode.values) {
        expect(SaleScreenWindowMode.fromStorage(mode.name), mode);
      }
    });
  });
}
