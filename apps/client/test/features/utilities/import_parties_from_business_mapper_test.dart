import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/utilities/application/import_parties_from_business_mapper.dart';
import 'package:billing_baba/features/utilities/models/import_item_preview_row.dart';
import 'package:flutter_test/flutter_test.dart';

PartyModel _party(
  String id,
  String name,
  String phone, {
  double openingBalance = 0,
}) {
  return PartyModel(
    id: id,
    name: name,
    phone: phone,
    openingBalance: openingBalance,
  );
}

void main() {
  final source = SourcePartiesSnapshot(
    parties: [
      _party('p1', 'Acme', '9876543210'),
      _party('p2', 'Zed Supplies', '9123456780'),
    ],
    outstandingIndex: const {'p1': 1500.0, 'p2': -250.0},
  );

  test('balances off -> every opening balance is 0.00', () {
    final rows = buildBusinessImportPreviewRows(
      source: source,
      existingParties: const [],
      includeBalances: false,
    );
    expect(rows.map((r) => r.importResult!.openingBalance), ['0.00', '0.00']);
  });

  test('balances on -> receivable positive, payable negative', () {
    final rows = buildBusinessImportPreviewRows(
      source: source,
      existingParties: const [],
      includeBalances: true,
    );
    expect(rows[0].importResult!.openingBalance, '1500.00');
    expect(rows[1].importResult!.openingBalance, '-250.00');
  });

  test('party already in current business is a non-importable duplicate', () {
    final rows = buildBusinessImportPreviewRows(
      source: source,
      existingParties: [_party('x', 'acme', '9000000001')],
      includeBalances: false,
    );
    expect(rows[0].status, ImportRowStatus.duplicate);
    expect(rows[0].canImport, isFalse);
    expect(rows[1].canImport, isTrue);
  });

  test('stored "+91 xxxxxxxxxx" phone format is importable', () {
    final rows = buildBusinessImportPreviewRows(
      source: SourcePartiesSnapshot(
        parties: [_party('p4', 'Formatted', '+91 8989898989')],
        outstandingIndex: const {},
      ),
      existingParties: const [],
      includeBalances: false,
    );
    expect(rows.single.status, ImportRowStatus.valid);
    expect(rows.single.importResult!.phone, '8989898989');
  });

  test('formatted phone of existing party still counts as duplicate', () {
    final rows = buildBusinessImportPreviewRows(
      source: SourcePartiesSnapshot(
        parties: [_party('p5', 'Other Name', '+91 9000000001')],
        outstandingIndex: const {},
      ),
      existingParties: [_party('x', 'Someone', '+91 9000000001')],
      includeBalances: false,
    );
    expect(rows.single.status, ImportRowStatus.duplicate);
  });

  test('party without mobile is copied without one', () {
    final rows = buildBusinessImportPreviewRows(
      source: SourcePartiesSnapshot(
        parties: [_party('p3', 'No Phone', '')],
        outstandingIndex: const {},
      ),
      existingParties: const [],
      includeBalances: false,
    );
    expect(rows.single.status, ImportRowStatus.valid);
    expect(rows.single.importResult!.phone, isEmpty);
  });

  test('empty source -> no rows', () {
    final rows = buildBusinessImportPreviewRows(
      source: const SourcePartiesSnapshot(parties: [], outstandingIndex: {}),
      existingParties: const [],
      includeBalances: true,
    );
    expect(rows, isEmpty);
  });
}
