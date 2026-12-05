import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/utilities/application/import_from_vyapar_mapper.dart';
import 'package:billing_baba/features/utilities/data/vyapar_backup_reader.dart';
import 'package:billing_baba/features/utilities/models/import_item_preview_row.dart';
import 'package:flutter_test/flutter_test.dart';

VyaparParty _party(
  String name, {
  String phone = '',
  String gstin = '',
  double balance = 0,
  double? creditLimit,
  String type = 'customer',
}) => VyaparParty(
  name: name,
  partyType: type,
  phone: phone,
  email: '',
  gstin: gstin,
  state: 'Delhi',
  billingAddress: 'MG Road',
  shippingAddress: '',
  balance: balance,
  creditLimit: creditLimit,
);

VyaparBackup _backup({
  List<VyaparParty> parties = const [],
  List<VyaparItem> items = const [],
}) => VyaparBackup(
  companyName: 'Sharma Stores',
  parties: parties,
  items: items,
  skippedItems: const [],
);

void main() {
  final asOf = DateTime(2026, 12, 5);

  group('parties', () {
    final backup = _backup(
      parties: [
        _party(
          'Ravi Traders',
          phone: '09876543210',
          gstin: '07AAACR5055K1Z5',
          balance: 1500,
          creditLimit: 20000,
        ),
        _party(
          'Kumar Supplies',
          phone: '+91 98765 43211',
          balance: -800,
          type: 'supplier',
        ),
        _party('Ravi Traders', phone: '9876543212'),
        _party('No Phone Party'),
      ],
    );

    test('today\'s balance becomes the opening balance as of today', () {
      final rows = buildVyaparPartyImportRows(
        backup: backup,
        existingParties: const [],
        includeBalances: true,
        asOf: asOf,
      );
      expect(rows[0].importResult!.openingBalance, '1500.00');
      expect(rows[0].importResult!.openingBalanceAsOfDate, asOf);
      // Payable keeps its minus sign (to pay).
      expect(rows[1].importResult!.openingBalance, '-800.00');
    });

    test('balances can be left out', () {
      final rows = buildVyaparPartyImportRows(
        backup: backup,
        existingParties: const [],
        includeBalances: false,
        asOf: asOf,
      );
      expect(rows[0].importResult!.openingBalance, '0.00');
      expect(rows[1].importResult!.openingBalance, '0.00');
    });

    test('carries address, GST type, credit limit and 10-digit mobile', () {
      final result = buildVyaparPartyImportRows(
        backup: backup,
        existingParties: const [],
        includeBalances: true,
        asOf: asOf,
      ).first.importResult!;
      expect(result.phone, '9876543210');
      expect(result.billingAddress, 'MG Road');
      expect(result.gstType, 'Registered Business - Regular');
      expect(result.hasCustomCreditLimit, isTrue);
      expect(result.creditLimit, '20000.00');
      expect(result.partyType, 'customer');
    });

    test('no GSTIN means unregistered, supplier type kept', () {
      final result = buildVyaparPartyImportRows(
        backup: backup,
        existingParties: const [],
        includeBalances: true,
        asOf: asOf,
      )[1].importResult!;
      expect(result.gstType, 'Unregistered/Consumer');
      expect(result.partyType, 'supplier');
      expect(result.hasCustomCreditLimit, isFalse);
    });

    test('the same name twice in the backup is flagged, not imported', () {
      final rows = buildVyaparPartyImportRows(
        backup: backup,
        existingParties: const [],
        includeBalances: true,
        asOf: asOf,
      );
      expect(rows[2].status, ImportRowStatus.duplicate);
      expect(rows[2].canImport, isFalse);
    });
  });

  test('a party without a mobile number is imported without one', () {
    final rows = buildVyaparPartyImportRows(
      backup: _backup(
        parties: [_party('Cash Sale'), _party('Walk-in', balance: 250)],
      ),
      existingParties: const [],
      includeBalances: true,
      asOf: asOf,
    );
    expect(rows.map((r) => r.status), everyElement(ImportRowStatus.valid));
    expect(rows.first.importResult!.phone, '');
    // Two parties without a number are not duplicates of each other.
    expect(rows[1].importResult!.openingBalance, '250.00');
  });

  test('a mobile that is given must still be valid', () {
    final rows = buildVyaparPartyImportRows(
      backup: _backup(parties: [_party('Short Number', phone: '12345')]),
      existingParties: const [],
      includeBalances: true,
      asOf: asOf,
    );
    expect(rows.single.status, ImportRowStatus.error);
  });

  group('items', () {
    const rice = VyaparItem(
      name: 'Basmati Rice',
      isService: false,
      code: 'RICE01',
      salePrice: 120,
      purchasePrice: 95,
      mrp: 130,
      taxPercent: 18,
      unit: 'Kg',
      hsnSac: '1006',
      stock: 40,
      description: 'Long grain',
      salePriceIncludesTax: true,
    );

    List<ImportItemPreviewRow> rows({required bool includeStock}) =>
        buildVyaparItemImportRows(
          backup: _backup(items: const [rice]),
          existingItems: const [],
          units: const [
            InventoryUnit(id: 'u-kg', fullName: 'Kilogram', shortName: 'Kg'),
          ],
          includeStock: includeStock,
        );

    test('stock in hand becomes opening stock when chosen', () {
      expect(rows(includeStock: true).first.importForm!.openingQty, 40);
      expect(rows(includeStock: false).first.importForm!.openingQty, 0);
    });

    test('carries code, MRP, description, GST and tax mode', () {
      final form = rows(includeStock: true).first.importForm!;
      expect(form.itemCode, 'RICE01');
      expect(form.mrp, 130);
      expect(form.description, 'Long grain');
      expect(form.taxRate, contains('18'));
      expect(form.salePrice, 120);
      expect(form.salePriceTaxMode, PriceTaxMode.withTax);
      expect(form.purchasePriceTaxMode, PriceTaxMode.withoutTax);
    });
  });
}
