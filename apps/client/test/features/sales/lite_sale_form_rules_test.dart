import 'package:billing_baba/features/sales/application/lite_sale_rules.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:flutter_test/flutter_test.dart';

SaleLineItem _line({String name = 'Atta', double qty = 2, double price = 100}) =>
    SaleLineItem(
      id: 'l1',
      itemName: name,
      qty: qty,
      pricePerUnit: price,
      priceIsTaxInclusive: false,
    );

void main() {
  group('liteSaleValidationError', () {
    test('needs a customer name', () {
      final form = AddSaleFormState(items: [_line()]);
      expect(
        liteSaleValidationError(form),
        'Enter the customer name',
      );
    });

    test('needs at least one item with a quantity', () {
      const form = AddSaleFormState(billingName: 'Asha');
      expect(liteSaleValidationError(form), 'Add at least one item');
    });

    test('a blank phone is fine', () {
      final form = AddSaleFormState(
        billingName: 'Asha',
        phone: '',
        items: [_line()],
      );
      expect(liteSaleValidationError(form), isNull);
    });

    test('a phone that is typed must be 10 digits', () {
      final form = AddSaleFormState(
        billingName: 'Asha',
        phone: '98765',
        items: [_line()],
      );
      expect(
        liteSaleValidationError(form),
        'Enter a valid 10 digit phone number',
      );
      expect(
        liteSaleValidationError(form.copyWith(phone: '9876543210')),
        isNull,
      );
    });
  });

  group('liteSaleFullyReceived', () {
    test('cash sales are fully received, credit sales are not', () {
      expect(
        liteSaleFullyReceived(const AddSaleFormState(saleType: SaleType.cash)),
        isTrue,
      );
      expect(
        liteSaleFullyReceived(const AddSaleFormState(saleType: SaleType.credit)),
        isFalse,
      );
    });
  });
}
