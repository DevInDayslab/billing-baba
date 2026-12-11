import 'package:billing_baba/features/business/models/business_profile_model.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/lite_sale_preview_data.dart';
import 'package:flutter_test/flutter_test.dart';

final _profile = BusinessProfileModel.fromJson(const {
  'id': 'b1',
  'name': 'Sharma Enterprises',
  'phone': '9876543210',
});

SaleLineItem _line(String name, double qty, double price) => SaleLineItem(
  id: name,
  itemName: name,
  qty: qty,
  pricePerUnit: price,
  priceIsTaxInclusive: false,
);

void main() {
  test('the preview shows the bill being typed, not a sample', () {
    final form = AddSaleFormState(
      billingName: 'Asha',
      invoiceDate: DateTime(2026, 12, 12),
      items: [_line('Atta', 2, 275), _line('Rice', 1, 495)],
    );

    final data = liteSalePreviewData(form, _profile);

    expect(data.businessName, 'Sharma Enterprises');
    expect(data.customerName, 'Asha');
    expect(data.date, DateTime(2026, 12, 12));
    expect(data.items.map((i) => i.name), ['Atta', 'Rice']);
    expect(data.items.first.qty, 2);
    expect(data.items.first.rate, 275);
    expect(data.items.first.amount, 550);
    expect(data.subtotal, 1045);
    expect(data.total, form.invoiceTotal);
  });

  test('empty and zero-quantity rows are left out', () {
    final form = AddSaleFormState(
      items: [
        _line('Atta', 2, 275),
        SaleLineItem.empty(id: 'blank'),
        _line('Rice', 0, 495),
      ],
    );

    expect(
      liteSalePreviewData(form, _profile).items.map((i) => i.name),
      ['Atta'],
    );
  });

  test('an empty bill previews as an empty bill', () {
    final data = liteSalePreviewData(const AddSaleFormState(), _profile);
    expect(data.items, isEmpty);
    expect(data.total, 0);
  });
}
