import 'dart:io';

import 'package:archive/archive.dart';
import 'package:billing_baba/features/utilities/data/tally_ledger_reader.dart';
import 'package:billing_baba/features/utilities/data/vyapar_backup_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:justkawal_excel_updated/justkawal_excel_updated.dart';

/// A ledger list laid out the way Tally exports it.
List<int> _ledgerWorkbook(List<List<Object?>> rows) {
  final excel = Excel.createExcel();
  final sheet = excel['Ledger'];
  excel.setDefaultSheet('Ledger');
  for (final row in rows) {
    sheet.appendRow([
      for (final value in row)
        switch (value) {
          null => null,
          final int v => IntCellValue(v),
          final double v => DoubleCellValue(v),
          final Object v => TextCellValue(v.toString()),
        },
    ]);
  }
  return excel.encode()!;
}

const _header = [
  'Name',
  'Group Name',
  'Ledger - Opening Balance',
  'Ledger Opening Balance - Dr/Cr',
  'Address',
  'State',
  'Country',
  'Pincode',
  'GSTIN/UIN',
  'Mobile No.',
];

void main() {
  final backup = TallyLedgerReader.parse(
    _ledgerWorkbook([
      _header,
      [
        'National Traders',
        'Sundry Debtors',
        15200,
        'Dr',
        '12 MG Road',
        'Karnataka',
        'India',
        '560001',
        '29AABCU9603R1ZM',
        '+91 98765 43210',
      ],
      [null, null, null, null, 'Near LIC building'],
      ['Titan Corporation', 'Sundry Creditors', 15000, 'Cr'],
      ['HDFC Bank', 'Bank Accounts', 10200, 'Dr'],
      ['Tax - CGST @ 9 %', 'Duties & Taxes'],
      ['Sales', 'Sales Accounts'],
      ['Delhi Debtors Pvt', 'Debtors - Delhi', '1,250.50', 'Dr'],
    ]),
  );

  test('customers and suppliers come from Sundry Debtors and Creditors', () {
    expect(
      {for (final p in backup.parties) p.name: p.partyType},
      {
        'National Traders': 'customer',
        'Titan Corporation': 'supplier',
        'Delhi Debtors Pvt': 'customer',
      },
    );
  });

  test('Dr is to receive, Cr is to pay', () {
    final balance = {for (final p in backup.parties) p.name: p.balance};
    expect(balance['National Traders'], 15200);
    expect(balance['Titan Corporation'], -15000);
    expect(balance['Delhi Debtors Pvt'], 1250.5);
  });

  test('address lines on following rows and the pincode are joined', () {
    expect(
      backup.parties.first.billingAddress,
      '12 MG Road, Near LIC building, 560001',
    );
  });

  test('GSTIN, state and phone are carried', () {
    final national = backup.parties.first;
    expect(national.gstin, '29AABCU9603R1ZM');
    expect(national.state, 'Karnataka');
    expect(national.phone, '+91 98765 43210');
  });

  test('other ledgers are listed as not imported, with why', () {
    expect(
      {for (final s in backup.skippedItems) s.name: s.reason},
      {
        'HDFC Bank': 'Bank or cash account',
        'Tax - CGST @ 9 %': 'Tax ledger',
        'Sales': 'Not a customer or supplier (Sales Accounts)',
      },
    );
  });

  test('columns are found by header, in any order', () {
    final reordered = TallyLedgerReader.parse(
      _ledgerWorkbook([
        ['Opening Balance', 'Under', 'Ledger Name', 'Opening Balance Dr/Cr'],
        [500, 'Sundry Creditors', 'Ravi Supplies', 'Cr'],
      ]),
    );
    expect(reordered.parties.single.name, 'Ravi Supplies');
    expect(reordered.parties.single.balance, -500);
  });

  test('a file that is not a Tally ledger list is refused clearly', () {
    expect(
      () => TallyLedgerReader.parse(
        _ledgerWorkbook([
          ['Item', 'Price'],
          ['Rice', 50],
        ]),
      ),
      throwsA(
        isA<VyaparBackupException>().having(
          (e) => e.message,
          'message',
          contains('not a Tally ledger list'),
        ),
      ),
    );
    expect(
      () => TallyLedgerReader.parse('hello'.codeUnits),
      throwsA(isA<VyaparBackupException>()),
    );
  });

  // Tally's own sample, kept in the git-ignored integration_samples folder.
  final sample = File(
    '../../integration_samples/tally/ledgers-default-template.zip',
  );
  test(
    'reads Tally\'s own ledger template',
    () {
      final zip = ZipDecoder().decodeBytes(sample.readAsBytesSync());
      final xlsx = zip.files.firstWhere((f) => f.name.endsWith('.xlsx'));
      final real = TallyLedgerReader.parse(xlsx.readBytes()!);

      final byName = {for (final p in real.parties) p.name: p};
      expect(
        byName.keys,
        containsAll(['National Traders', 'Titan Corporation']),
      );
      expect(byName['National Traders']!.balance, 15200);
      expect(byName['Titan Corporation']!.balance, -15000);
      expect(
        byName['ABC Company Limited']!.billingAddress,
        contains('Near LIC building'),
      );
      expect(real.skippedItems.map((s) => s.name), contains('HDFC Bank'));
    },
    skip: sample.existsSync() ? false : 'Tally sample not on this machine',
  );
}
