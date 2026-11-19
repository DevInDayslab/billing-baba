import 'package:billing_baba/features/parties/models/party_timeline_row.dart';
import 'package:billing_baba/features/parties/utils/party_timeline_running_balance.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('running balance includes opening, sales, and payment in', () {
  final rows = applyPartyTimelineRunningBalances(
      openingBalance: 0.25,
      rows: [
        PartyTimelineRow(
          id: 'sale-1',
          source: 'sales_documents',
          sourceType: 'tax_invoice',
          type: 'Sale Invoice',
          referenceId: 'sale-1',
          referenceType: 'sales_documents',
          createdAt: DateTime(2026, 10, 13, 12, 4),
          documentDate: DateTime(2026, 10, 13),
          total: 701.75,
          balance: 0,
        ),
        PartyTimelineRow(
          id: 'pin-1',
          source: 'sales_documents',
          sourceType: 'payment_in',
          type: 'Payment In',
          referenceId: 'pin-1',
          referenceType: 'sales_documents',
          createdAt: DateTime(2026, 10, 31, 13, 8),
          documentDate: DateTime(2026, 10, 31),
          total: 1500,
          balance: 0,
        ),
        PartyTimelineRow(
          id: 'pos-1',
          source: 'sales_documents',
          sourceType: 'pos',
          type: 'Sale Invoice',
          referenceId: 'pos-1',
          referenceType: 'sales_documents',
          createdAt: DateTime(2026, 11, 19, 12, 50),
          documentDate: DateTime(2026, 11, 19),
          total: 16992,
          balance: 16992,
        ),
      ],
    );

    final byId = {for (final row in rows) row.id: row.balance};
    expect(byId['sale-1'], 0.25);
    expect(byId['pin-1'], closeTo(-1499.75, 0.001));
    expect(byId['pos-1'], closeTo(15492.25, 0.001));
  });
}