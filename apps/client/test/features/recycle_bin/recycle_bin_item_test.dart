import 'package:billing_baba/features/recycle_bin/models/recycle_bin_item.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('RecycleBinItem.fromJson maps API recycle bin row', () {
    final item = RecycleBinItem.fromJson({
      'entity_type': 'expense',
      'entity_id': '550e8400-e29b-41d4-a716-446655440000',
      'label': 'Office rent',
      'party_name': 'Landlord',
      'amount': '12000',
      'transaction_date': '2026-01-15',
      'deleted_at': '2026-02-01T10:00:00.000Z',
      'days_remaining': 45,
    });

    expect(item.entityType, 'expense');
    expect(item.entityId, '550e8400-e29b-41d4-a716-446655440000');
    expect(item.label, 'Office rent');
    expect(item.partyName, 'Landlord');
    expect(item.amount, '12000');
    expect(item.daysRemaining, 45);
  });

  RecycleBinItem item(String type, String? subtype, {String label = 'X1'}) =>
      RecycleBinItem(
        entityType: type,
        entityId: 'id',
        label: label,
        subtype: subtype,
        deletedAt: DateTime.utc(2026),
        daysRemaining: 1,
      );

  test('typeLabel names the specific transaction type', () {
    expect(item('sales_document', 'tax_invoice').typeLabel, 'Tax Invoice');
    expect(item('sales_document', 'sales_return').typeLabel, 'Sale Return');
    expect(item('sales_document', null).typeLabel, 'Sale');
    expect(
      item('purchase_document', 'purchase_bill').typeLabel,
      'Purchase Bill',
    );
    expect(item('payment', 'received').typeLabel, 'Payment In');
    expect(item('loan_transaction', 'repayment').typeLabel, 'Loan Repayment');
    expect(item('expense', null).typeLabel, 'Expense');
  });

  test('displayTitle falls back to the type when the label is a raw code', () {
    expect(
      item('sales_document', 'tax_invoice', label: 'INV2').displayTitle,
      'INV2',
    );
    expect(
      item('sales_document', 'tax_invoice', label: 'tax_invoice').displayTitle,
      'Tax Invoice',
    );
  });
}
