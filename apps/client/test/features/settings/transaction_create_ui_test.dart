import 'package:billing_baba/features/sales/models/sale_invoice_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Billing Type (Lite / Full sale) applies only to the classic form', () {
    expect(SaleTransactionCreateUi.classicForm.usesBillingType, isTrue);
    expect(SaleTransactionCreateUi.saleScreen.usesBillingType, isFalse);
  });
}
