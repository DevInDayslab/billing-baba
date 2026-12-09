import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:billing_baba/features/utilities/data/tally_reader.dart';
import 'package:billing_baba/features/utilities/data/vyapar_backup_reader.dart';
import 'package:billing_baba/features/utilities/data/vyapar_history.dart';
import 'package:billing_baba/features/utilities/data/xlsx_rows.dart';
import 'package:flutter_test/flutter_test.dart';

/// A minimal .xlsx with one sheet of [rows], written the way Tally does:
/// shared strings, numbers as numbers, dates as Excel day numbers, and a
/// style using built-in number format 43, which general Excel libraries
/// reject.
List<int> xlsx(
  List<List<Object?>> rows, {
  String sheet = 'Accounting Voucher',
}) {
  final strings = <String>[];
  int sharedIndex(String s) {
    final i = strings.indexOf(s);
    if (i >= 0) return i;
    strings.add(s);
    return strings.length - 1;
  }

  String col(int i) {
    var n = i + 1;
    var out = '';
    while (n > 0) {
      final r = (n - 1) % 26;
      out = String.fromCharCode(65 + r) + out;
      n = (n - 1) ~/ 26;
    }
    return out;
  }

  String esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  final sheetXml = StringBuffer(
    '<?xml version="1.0" encoding="UTF-8"?><worksheet '
    'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<sheetData>',
  );
  for (final (r, row) in rows.indexed) {
    sheetXml.write('<row r="${r + 1}">');
    for (final (c, value) in row.indexed) {
      if (value == null) continue;
      final ref = '${col(c)}${r + 1}';
      if (value is num) {
        sheetXml.write('<c r="$ref" s="1"><v>$value</v></c>');
      } else {
        sheetXml.write(
          '<c r="$ref" t="s"><v>${sharedIndex(value.toString())}</v></c>',
        );
      }
    }
    sheetXml.write('</row>');
  }
  sheetXml.write('</sheetData></worksheet>');

  final shared = StringBuffer(
    '<?xml version="1.0" encoding="UTF-8"?><sst '
    'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
  );
  for (final s in strings) {
    shared.write('<si><t xml:space="preserve">${esc(s)}</t></si>');
  }
  shared.write('</sst>');

  final files = {
    '[Content_Types].xml':
        '<?xml version="1.0"?><Types '
        'xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '</Types>',
    'xl/workbook.xml':
        '<?xml version="1.0"?><workbook '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="${esc(sheet)}" sheetId="1" r:id="rId1"/></sheets>'
        '</workbook>',
    'xl/_rels/workbook.xml.rels':
        '<?xml version="1.0"?><Relationships>'
        '<Relationship Id="rId1" Target="worksheets/sheet1.xml"/>'
        '</Relationships>',
    'xl/styles.xml':
        '<?xml version="1.0"?><styleSheet><cellXfs count="2"><xf numFmtId="0"/>'
        '<xf numFmtId="43" applyNumberFormat="1"/></cellXfs></styleSheet>',
    'xl/worksheets/sheet1.xml': sheetXml.toString(),
    'xl/sharedStrings.xml': shared.toString(),
  };
  final archive = Archive();
  for (final e in files.entries) {
    archive.addFile(ArchiveFile.bytes(e.key, utf8.encode(e.value)));
  }
  return ZipEncoder().encode(archive);
}

// 1 Apr 2023 and the days after, as Excel day numbers.
const apr1 = 45017;

const voucherHeader = [
  'Voucher Date',
  'Voucher Type Name',
  'Voucher Number',
  'Buyer/Supplier - GSTIN/UIN',
  'Buyer/Supplier - State',
  'Ledger Name',
  'Ledger Amount ',
  'Ledger Amount Dr/Cr',
  'Item Name',
  'Billed Quantity',
  'Item Rate',
  'Item Rate per',
  'Item Amount',
  'POS Details - Gift Voucher Amount',
  'POS Details - Cash Amount',
];

List<Object?> row({
  int? date,
  String? type,
  String? number,
  String? gstin,
  String? state,
  String? ledger,
  num? amount,
  String? drCr,
  String? item,
  num? qty,
  num? rate,
  String? per,
  num? itemAmount,
  num? gift,
  num? cash,
}) => [
  date,
  type,
  number,
  gstin,
  state,
  ledger,
  amount,
  drCr,
  item,
  qty,
  rate,
  per,
  itemAmount,
  gift,
  cash,
];

void main() {
  test('reads cells of a Tally workbook that Excel libraries reject', () {
    final sheets = XlsxRows.read(
      xlsx([
        ['Name', 'Amount'],
        ['A & B', 12.5],
      ]),
    );
    expect(sheets['Accounting Voucher'], [
      ['Name', 'Amount'],
      ['A & B', '12.5'],
    ]);
  });

  group('vouchers', () {
    final ledgers = xlsx(sheet: 'Ledger', [
      [
        'Name',
        'Group Name',
        'Ledger - Opening Balance',
        'Ledger Opening Balance - Dr/Cr',
        'State',
      ],
      ['National Traders', 'Sundry Debtors', 1000, 'Dr', 'Karnataka'],
      ['Titan Corporation', 'Sundry Creditors', 500, 'Cr', 'Karnataka'],
      ['HDFC Bank', 'Bank Accounts', 0, 'Dr', null],
    ]);
    final vouchers = xlsx([
      voucherHeader,
      // Sale on credit: 2 items, 18% GST split as CGST + SGST.
      row(
        date: apr1,
        type: 'Sales',
        number: '101',
        gstin: '29ABCDE1234F1Z5',
        state: 'Karnataka',
        ledger: 'National Traders',
        amount: 3540,
        drCr: 'Dr',
      ),
      row(
        ledger: 'Sales',
        amount: 3000,
        drCr: 'Cr',
        item: 'Marker',
        qty: 10,
        rate: 100,
        per: 'Nos',
        itemAmount: 1000,
      ),
      row(item: 'Pen', qty: 20, rate: 100, per: 'Nos', itemAmount: 2000),
      row(ledger: 'Tax - CGST @ 9 %', amount: 270, drCr: 'Cr'),
      row(ledger: 'Tax - SGST @ 9 %', amount: 270, drCr: 'Cr'),
      // POS: party named on a row with no amount; 3000 on account (gift
      // voucher), 540 in cash.
      row(
        date: apr1 + 1,
        type: 'POS',
        number: 'P1',
        ledger: 'National Traders',
        gift: 3000,
        cash: 540,
      ),
      row(
        ledger: 'Sales',
        amount: 3000,
        drCr: 'Cr',
        item: 'Marker',
        qty: 30,
        rate: 100,
        per: 'Nos',
        itemAmount: 3000,
      ),
      row(ledger: 'Tax - IGST @ 18 %', amount: 540, drCr: 'Cr'),
      // Purchase from the supplier.
      row(
        date: apr1 + 2,
        type: 'Purchase',
        number: 'B-7',
        ledger: 'Titan Corporation',
        amount: 1180,
        drCr: 'Cr',
      ),
      row(
        ledger: 'Purchase',
        amount: 1000,
        drCr: 'Dr',
        item: 'Pen',
        qty: 50,
        rate: 20,
        per: 'Nos',
        itemAmount: 1000,
      ),
      row(ledger: 'Input IGST', amount: 180, drCr: 'Dr'),
      // Receipt and payment through the bank.
      row(
        date: apr1 + 3,
        type: 'Receipt',
        number: 'R1',
        ledger: 'National Traders',
        amount: 2000,
        drCr: 'Cr',
      ),
      row(ledger: 'HDFC Bank', amount: 2000, drCr: 'Dr'),
      row(
        date: apr1 + 4,
        type: 'Payment',
        number: 'PY1',
        ledger: 'Titan Corporation',
        amount: 1180,
        drCr: 'Dr',
      ),
      row(ledger: 'Cash', amount: 1180, drCr: 'Cr'),
      // An accounting-only sale: no items, kept in the opening balance.
      row(
        date: apr1 + 5,
        type: 'Sales',
        number: '102',
        ledger: 'National Traders',
        amount: 500,
        drCr: 'Dr',
      ),
      row(ledger: 'Sales', amount: 500, drCr: 'Cr'),
      // A journal is not imported.
      row(
        date: apr1 + 6,
        type: 'Journal',
        number: 'J1',
        ledger: 'Rent',
        amount: 100,
        drCr: 'Dr',
      ),
    ]);

    late final VyaparBackup backup;
    setUpAll(() => backup = TallyReader.parseAll([ledgers, vouchers]));

    test('sales, POS and purchases become bills with their lines', () {
      expect(backup.documents, hasLength(3));
      final sale = backup.documents[0];
      expect(sale.kind, VyaparDocumentKind.sale);
      expect(sale.number, '101');
      expect(sale.partyName, 'National Traders');
      expect(sale.date, DateTime(2023, 4, 1));
      expect(sale.total, 3540);
      expect(sale.paidAmount, 0);
      expect(sale.lines.map((l) => l.itemName), ['Marker', 'Pen']);
      expect(sale.lines.first.quantity, 10);
      expect(sale.lines.first.unitPrice, 100);
      expect(sale.lines.first.taxPercent, 18);

      final pos = backup.documents[1];
      expect(pos.partyName, 'National Traders');
      expect(pos.total, 3540);
      expect(pos.paidAmount, 540, reason: 'cash taken at the counter');

      final purchase = backup.documents[2];
      expect(purchase.kind, VyaparDocumentKind.purchase);
      expect(purchase.partyName, 'Titan Corporation');
      expect(purchase.total, 1180);
      expect(purchase.lines.single.taxPercent, 18);
    });

    test('receipts and payments become payments', () {
      expect(backup.payments, hasLength(2));
      expect(backup.payments[0].isReceived, isTrue);
      expect(backup.payments[0].partyName, 'National Traders');
      expect(backup.payments[0].amount, 2000);
      expect(backup.payments[0].paymentMode, 'bank_transfer');
      expect(backup.payments[1].isReceived, isFalse);
      expect(backup.payments[1].paymentMode, 'cash');
    });

    test('balances are opening plus every voucher, as of today', () {
      final byName = {for (final p in backup.parties) p.name: p};
      // 1000 opening + 3540 sale + (3540 - 540) POS - 2000 receipt
      // + 500 accounting-only sale.
      expect(byName['National Traders']!.balance, 6040);
      // -500 opening - 1180 purchase + 1180 payment.
      expect(byName['Titan Corporation']!.balance, -500);
      expect(byName.containsKey('HDFC Bank'), isFalse);
    });

    test('items carry rate, unit and GST; stock never below zero', () {
      final byName = {for (final i in backup.items) i.name: i};
      expect(byName['Marker']!.salePrice, 100);
      expect(byName['Marker']!.unit, 'Nos');
      expect(byName['Marker']!.taxPercent, 18);
      expect(byName['Marker']!.stock, 0, reason: 'only sold');
      // 50 bought - 20 sold.
      expect(byName['Pen']!.stock, 30);
      expect(byName['Pen']!.purchasePrice, 20);
    });

    test('says what is not imported and why', () {
      final reasons = {for (final s in backup.skippedHistory) s.name: s.reason};
      expect(reasons['Sales 102'], contains('opening balance'));
      expect(reasons['Journal J1'], contains('Only sales'));
    });
  });

  test('a file that is not a Tally export is refused with a hint', () {
    expect(
      () => TallyReader.parseAll([utf8.encode('not a workbook')]),
      throwsA(isA<VyaparBackupException>()),
    );
  });

  test('dates written as text are read day first', () {
    final backup = TallyReader.parseAll([
      xlsx([
        voucherHeader,
        row(
          type: 'Receipt',
          ledger: 'Walk In',
          amount: 10,
          drCr: 'Cr',
        )..[0] = '5-Apr-2024',
        row(ledger: 'Cash', amount: 10, drCr: 'Dr'),
        row(
          type: 'Receipt',
          ledger: 'Walk In',
          amount: 10,
          drCr: 'Cr',
        )..[0] = '06/04/2024',
        row(ledger: 'Cash', amount: 10, drCr: 'Dr'),
      ]),
    ]);
    expect(backup.payments.map((p) => p.date), [
      DateTime(2024, 4, 5),
      DateTime(2024, 4, 6),
    ]);
  });

  test('a voucher in two exports is brought across once', () {
    List<int> book() => xlsx([
      voucherHeader,
      row(
        date: 45383,
        type: 'Receipt',
        number: '7',
        ledger: 'Acme',
        amount: 50,
        drCr: 'Cr',
      ),
      row(ledger: 'Cash', amount: 50, drCr: 'Dr'),
    ]);
    final backup = TallyReader.parseAll([book(), book()]);
    expect(backup.payments, hasLength(1));
    expect(backup.parties.single.balance, -50);
  });
}
