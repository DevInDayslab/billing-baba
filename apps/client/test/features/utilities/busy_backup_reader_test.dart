import 'dart:io';
import 'dart:typed_data';

import 'package:billing_baba/features/utilities/data/busy_backup_reader.dart';
import 'package:billing_baba/features/utilities/data/vyapar_backup_reader.dart';
import 'package:billing_baba/features/utilities/data/vyapar_history.dart';
import 'package:flutter_test/flutter_test.dart';

/// BUSY tables as rows, the way the Access file holds them. In Tran2 a
/// debit is negative and a credit positive.
class FakeBusyTables implements BusyTables {
  FakeBusyTables(this.tables);

  final Map<String, List<Map<String, Object?>>> tables;

  @override
  bool hasTable(String name) => tables.containsKey(name);

  @override
  List<Map<String, Object?>> rows(String table) => tables[table] ?? const [];
}

Map<String, Object?> master(
  int code,
  int type,
  String name, {
  int parent = 0,
  Object? cm1,
  double? d3,
  bool b1 = false,
  String? hsn,
}) => {
  'Code': code,
  'MasterType': type,
  'Name': name,
  'ParentGrp': parent,
  'CM1': cm1,
  'D3': d3,
  'B1': b1,
  'HSNCode': hsn,
};

Map<String, Object?> line(
  int vch,
  int rec,
  int masterCode,
  double value1, {
  double value3 = 0,
  int sr = 1,
  bool settles = false,
}) => {
  'VchCode': vch,
  'RecType': rec,
  'MasterCode1': masterCode,
  'Value1': value1,
  'Value3': value3,
  'SrNo': sr,
  'B1': settles,
};

void main() {
  // Groups, accounts, an item and a unit, as BUSY numbers them.
  final masters = [
    master(102, 1, 'Current Assets'),
    master(103, 1, 'Current Liabilities'),
    master(111, 1, 'Cash-in-hand', parent: 102),
    master(112, 1, 'Bank Accounts', parent: 102),
    master(116, 1, 'Sundry Debtors', parent: 102),
    master(117, 1, 'Sundry Creditors', parent: 103),
    master(123, 1, 'Sale'),
    master(1, 2, 'Cash', parent: 111),
    master(4, 2, 'Sales', parent: 123),
    master(9, 2, 'HDFC', parent: 112),
    master(1140, 2, 'SGST', parent: 103),
    master(1141, 2, 'CGST', parent: 103),
    master(200, 2, 'Acme Stores', parent: 116),
    master(201, 2, 'Bulk Supplies', parent: 117),
    master(455, 8, 'Pcs.'),
    master(300, 6, 'Widget', cm1: 455, d3: 100, hsn: '8471'),
  ];

  final tables = FakeBusyTables({
    'Master1': masters,
    'MasterAddressInfo': [
      {
        'MasterCode': 200,
        'Address1': '12 MG Road',
        'Address2': 'Delhi - 110001',
        'PINCode': '110001',
        'Mobile': '9800000001',
        'GSTNo': '07abcde1234f1z5',
        'StateCodeLong': 1052,
      },
    ],
    'Folio1': [
      {'MasterCode': 200, 'MasterType': 2, 'D1': -500.0},
    ],
    'Tran1': [
      // Sale of 2 widgets to Acme: 236 with 18% GST, 100 paid by card.
      {
        'VchCode': 1,
        'VchType': 9,
        'Date': DateTime(2025, 4, 1),
        'VchNo': 'S/1',
        'MasterCode1': 200,
        'VchAmtBaseCur': 236.0,
      },
      // Cash sale of 1 widget to a walk-in customer.
      {
        'VchCode': 2,
        'VchType': 9,
        'Date': DateTime(2025, 4, 2),
        'VchNo': 'S/2',
        'MasterCode1': 1,
        'VchAmtBaseCur': 118.0,
      },
      // Receipt of 50 from Acme into the bank.
      {
        'VchCode': 3,
        'VchType': 14,
        'Date': DateTime(2025, 4, 3),
        'VchNo': 'R/1',
        'VchAmtBaseCur': 50.0,
      },
      // A journal crediting the supplier 300: kept in its opening.
      {
        'VchCode': 4,
        'VchType': 16,
        'Date': DateTime(2025, 4, 4),
        'VchNo': 'J/1',
        'VchAmtBaseCur': 300.0,
      },
    ],
    'Tran2': [
      line(1, 2, 300, 2, value3: -200),
      line(1, 1, 200, -236),
      line(1, 1, 4, 200),
      line(1, 1, 1141, 18),
      line(1, 1, 1140, 18),
      line(1, 1, 9, -100, settles: true),
      line(1, 1, 200, 100, settles: true),
      line(2, 2, 300, 1, value3: -100),
      line(2, 1, 1, -118),
      line(2, 1, 4, 100),
      line(2, 1, 1141, 9),
      line(2, 1, 1140, 9),
      line(3, 1, 200, 50),
      line(3, 1, 9, -50),
      line(4, 1, 4, -300),
      line(4, 1, 201, 300),
    ],
    'VchGSTSumItemWise': [
      {'VchCode': 1, 'ItemSrNo': 1, 'TaxRate': 9.0, 'TaxRate1': 9.0},
      {'VchCode': 2, 'ItemSrNo': 1, 'TaxRate': 9.0, 'TaxRate1': 9.0},
    ],
  });

  late final VyaparBackup backup;
  setUpAll(
    () => backup = BusyBackupReader.fromTables(tables, companyName: 'Demo'),
  );

  test('debtors and creditors become customers and suppliers', () {
    final byName = {for (final p in backup.parties) p.name: p};
    expect(byName.keys, unorderedEquals(['Acme Stores', 'Bulk Supplies']));
    final acme = byName['Acme Stores']!;
    expect(acme.partyType, 'customer');
    expect(acme.phone, '9800000001');
    expect(acme.gstin, '07ABCDE1234F1Z5');
    expect(acme.billingAddress, '12 MG Road, Delhi - 110001');
    expect(byName['Bulk Supplies']!.partyType, 'supplier');
  });

  test('balances are opening plus every voucher, as of today', () {
    final byName = {for (final p in backup.parties) p.name: p};
    // 500 opening (debit) + 236 sale - 100 card - 50 receipt.
    expect(byName['Acme Stores']!.balance, 586);
    // Journal credit of 300: owed to the supplier.
    expect(byName['Bulk Supplies']!.balance, -300);
  });

  test('sales become bills with lines, GST and what was paid', () {
    expect(backup.documents, hasLength(2));
    final sale = backup.documents.first;
    expect(sale.kind, VyaparDocumentKind.sale);
    expect(sale.number, 'S/1');
    expect(sale.partyName, 'Acme Stores');
    expect(sale.total, 236);
    expect(sale.paidAmount, 100);
    expect(sale.paymentMode, 'bank_transfer');
    expect(sale.lines.single.itemName, 'Widget');
    expect(sale.lines.single.quantity, 2);
    expect(sale.lines.single.unitPrice, 100);
    expect(sale.lines.single.taxPercent, 18);

    final cash = backup.documents.last;
    expect(cash.partyName, isEmpty, reason: 'walk-in');
    expect(cash.paidAmount, 118);
  });

  test('a receipt against the bank becomes a payment in', () {
    expect(backup.payments, hasLength(1));
    expect(backup.payments.single.isReceived, isTrue);
    expect(backup.payments.single.amount, 50);
    expect(backup.payments.single.paymentMode, 'bank_transfer');
  });

  test('a journal is listed as kept in the opening balance', () {
    expect(backup.skippedHistory.single.reason, contains('opening balance'));
  });

  test('items keep unit, HSN and GST', () {
    final widget = backup.items.single;
    expect(widget.unit, 'Pcs');
    expect(widget.hsnSac, '8471');
    expect(widget.taxPercent, 18);
    expect(widget.stock, 0, reason: 'only sold, never below zero');
  });

  test('a file that is not a BUSY backup is refused with a hint', () {
    expect(
      () => BusyBackupReader.parse(Uint8List.fromList([1, 2, 3])),
      throwsA(isA<VyaparBackupException>()),
    );
  });

  // BUSY's own demo company, kept outside the repo. Runs where it exists.
  final sample = File(
    '../../integration_samples/busy/service-industry-template.zip',
  );
  test(
    'reads BUSY\'s demo backup end to end',
    () {
      final b = BusyBackupReader.parse(sample.readAsBytesSync());
      expect(b.companyName, 'Busy for Service Industries');
      expect(b.parties, hasLength(11));
      expect(b.items, hasLength(5));
      expect(b.documents, hasLength(6));
      expect(
        b.documents.fold<double>(0, (s, d) => s + d.total),
        17346,
      );
      final abc = b.parties.firstWhere((p) => p.name == 'ABC Buildings');
      expect(abc.balance, -2360);
    },
    skip: sample.existsSync() ? false : 'BUSY sample not on this machine',
  );
}
