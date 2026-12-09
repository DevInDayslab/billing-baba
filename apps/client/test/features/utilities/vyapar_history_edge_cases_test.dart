import 'dart:io';
import 'dart:typed_data';

import 'package:billing_baba/features/utilities/application/import_from_vyapar_mapper.dart';
import 'package:billing_baba/features/utilities/application/vyapar_history_mapper.dart';
import 'package:billing_baba/features/utilities/data/vyapar_backup_reader.dart';
import 'package:billing_baba/features/utilities/data/vyapar_history.dart';
import 'package:billing_baba/features/utilities/models/import_item_preview_row.dart'
    show ImportRowStatus;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

/// A Vyapar database holding the awkward bills real backups have.
Uint8List _backupWithHistory() {
  final dir = Directory.systemTemp.createTempSync('vyapar_history_');
  final path = '${dir.path}/test.vyp';
  sqlite3.open(path)
    ..execute('''
      CREATE TABLE kb_firms (firm_id INTEGER, firm_name TEXT);
      INSERT INTO kb_firms VALUES (1, 'Sharma Stores');
      CREATE TABLE kb_names (
        name_id INTEGER, full_name TEXT, phone_number TEXT, email TEXT,
        amount REAL, address TEXT, name_type INTEGER,
        name_gstin_number TEXT, name_state TEXT, name_shipping_address TEXT,
        credit_limit REAL, credit_limit_enabled INTEGER);
      INSERT INTO kb_names VALUES
        (1, 'Ravi', '9876543210', '', 0, '', 1, '', '', '', 0, 0),
        (2, 'Avvy', '9876543210', '', 0, '', 1, '', '', '', 0, 0);
      CREATE TABLE kb_tax_code (tax_code_id INTEGER, tax_rate REAL,
        tax_code_type INTEGER, tax_rate_type INTEGER);
      CREATE TABLE kb_item_units (unit_id INTEGER, unit_name TEXT,
        unit_short_name TEXT);
      CREATE TABLE kb_items (
        item_id INTEGER, item_name TEXT, item_sale_unit_price REAL,
        item_purchase_unit_price REAL, item_stock_quantity REAL,
        item_type INTEGER, item_code TEXT, base_unit_id INTEGER,
        item_hsn_sac_code TEXT, item_tax_id INTEGER, item_tax_type INTEGER,
        item_tax_type_purchase INTEGER, item_description TEXT,
        item_is_active INTEGER, item_mrp REAL);
      INSERT INTO kb_items VALUES
        (1, 'Rice', 100, 80, 10, 1, '', NULL, '', NULL, 2, 2, '', 1, 0);
      CREATE TABLE kb_transactions (txn_id INTEGER, txn_name_id INTEGER,
        txn_type INTEGER, txn_date TEXT, txn_date_modified TEXT,
        txn_invoice_prefix TEXT, txn_ref_number_char TEXT,
        txn_cash_amount REAL, txn_balance_amount REAL,
        txn_payment_type_id INTEGER, txn_description TEXT,
        txn_discount_amount REAL);
      INSERT INTO kb_transactions VALUES
        -- walk-in cash sale: no customer
        (1, NULL, 1, '2026-04-01', '', '', '1', 200, 0, NULL, '', 0),
        -- purchase with no supplier
        (2, NULL, 2, '2026-04-02', '', '', '', 0, 80, NULL, '', 0),
        -- amount-only sale, no items
        (3, 1, 1, '2026-04-03', '', '', '2', 0, 500, NULL, '', 0),
        -- sale with a discount on the whole bill
        (4, 1, 1, '2026-04-04', '', '', '3', 0, 250, NULL, '', 50),
        -- sale with a broken date
        (5, 1, 1, 'not a date', '', '', '4', 0, 100, NULL, '', 0),
        -- payment with no party, and one of zero
        (6, NULL, 3, '2026-04-05', '', '', '', 100, 0, NULL, '', 0),
        (7, 1, 3, '2026-04-05', '', '', '', 0, 0, NULL, '', 0);
      CREATE TABLE kb_lineitems (lineitem_id INTEGER, lineitem_txn_id INTEGER,
        item_id INTEGER, quantity REAL, lineitem_free_quantity REAL,
        priceperunit REAL, lineitem_discount_amount REAL,
        lineitem_tax_id INTEGER);
      INSERT INTO kb_lineitems VALUES
        (1, 1, 1, 2, 0, 100, 0, NULL),
        (2, 2, 1, 1, 0, 80, 0, NULL),
        (3, 4, 1, 2, 0, 100, 0, NULL),
        (4, 4, 1, 1, 0, 100, 0, NULL),
        (5, 5, 1, 1, 0, 100, 0, NULL);
    ''')
    ..close();
  final bytes = File(path).readAsBytesSync();
  dir.deleteSync(recursive: true);
  return bytes;
}

VyaparDocument _sale(String party, String number, {String item = 'Rice'}) =>
    VyaparDocument(
      kind: VyaparDocumentKind.sale,
      partyName: party,
      date: DateTime(2026, 4, 1),
      number: number,
      lines: [
        VyaparDocumentLine(
          itemName: item,
          quantity: 1,
          unitPrice: 100,
          discountAmount: 0,
          taxPercent: 0,
        ),
      ],
      total: 100,
      paidAmount: 0,
      paymentMode: 'cash',
    );

void main() {
  late VyaparBackup backup;
  setUpAll(() async {
    backup = await VyaparBackupReader.read(_backupWithHistory());
  });

  group('reader', () {
    test('a walk-in sale with no customer still comes across', () {
      final walkIn = backup.documents.where((d) => d.number == '1').single;
      expect(walkIn.partyName, isEmpty);
    });

    test('what cannot come across is listed with a reason', () {
      expect(
        {for (final s in backup.skippedHistory) s.name: s.reason},
        {
          'Purchase bill': 'No supplier on the bill',
          'Sales invoice 2 (Ravi)': 'No items on the bill (amount only)',
          'Sales invoice 4 (Ravi)': 'No date in Vyapar',
          'Payment in 100.00': 'No party on the payment',
        },
      );
    });

    test('two parties sharing a phone both come across', () {
      final rows = buildVyaparPartyImportRows(
        backup: backup,
        existingParties: const [],
        includeBalances: true,
        asOf: DateTime(2026, 4, 1),
      );
      expect(
        {for (final r in rows) r.partyName: (r.status, r.mobile)},
        {
          'Ravi': (ImportRowStatus.valid, '9876543210'),
          'Avvy': (ImportRowStatus.valid, '-'),
        },
      );
    });

    test('a zero payment is ignored', () {
      expect(backup.payments, isEmpty);
    });

    test('a discount on the whole bill is spread over its lines', () {
      final d = backup.documents.where((d) => d.number == '3').single;
      // 300 of lines, 50 off: 2/3 on the first line, 1/3 on the second.
      expect(d.lines[0].discountAmount, closeTo(100 / 3, 1e-9));
      expect(d.lines[1].discountAmount, closeTo(50 / 3, 1e-9));
      expect(VyaparHistoryMapper.appTotal(d), closeTo(250, 0.01));
    });
  });

  group('plan', () {
    test('bills of a party already in the company are left out', () {
      final plan = VyaparHistoryMapper.plan(
        documents: [_sale('Ravi', '1'), _sale('Old Party', '2')],
        payments: [
          VyaparPayment(
            isReceived: true,
            partyName: 'Old Party',
            date: DateTime(2026, 4, 2),
            amount: 10,
            paymentMode: 'cash',
          ),
        ],
        newParties: {'RAVI'},
        newItems: {'RICE'},
      );
      expect(plan.documents.map((d) => d.number), ['1']);
      expect(plan.payments, isEmpty);
      expect(plan.skipped.map((s) => s.name), [
        'Sales invoice 2 (Old Party)',
        'Payment in 10.00 (Old Party)',
      ]);
    });

    test('names match whatever their case or spacing', () {
      final plan = VyaparHistoryMapper.plan(
        documents: [_sale(' ravi ', '1', item: 'rice ')],
        payments: const [],
        newParties: {'RAVI'},
        newItems: {'RICE'},
      );
      expect(plan.documents, hasLength(1));
    });

    test('a bill with an item not being added is left out', () {
      final plan = VyaparHistoryMapper.plan(
        documents: [_sale('Ravi', '1', item: 'Dal')],
        payments: const [],
        newParties: {'Ravi'},
        newItems: {'Rice'},
      );
      expect(plan.documents, isEmpty);
      expect(plan.skipped.single.reason, contains('item Dal'));
    });

    test('a walk-in sale needs no party', () {
      final plan = VyaparHistoryMapper.plan(
        documents: [_sale('', '1')],
        payments: const [],
        newParties: const {},
        newItems: {'Rice'},
      );
      expect(plan.documents, hasLength(1));
    });

    test('repeated bill numbers get a suffix', () {
      final plan = VyaparHistoryMapper.plan(
        documents: [_sale('Ravi', '7'), _sale('Ravi', '7'), _sale('Ravi', '7')],
        payments: const [],
        newParties: {'Ravi'},
        newItems: {'Rice'},
      );
      expect(plan.documents.map((d) => d.number), ['7', '7-2', '7-3']);
    });

    test('openings only take back the bills that will come across', () {
      final plan = VyaparHistoryMapper.plan(
        documents: [
          _sale('Ravi', '1'),
          _sale('Ravi', '2', item: 'Dal'),
        ],
        payments: const [],
        newParties: {'Ravi'},
        newItems: {'Rice'},
      );
      final opening = VyaparHistoryMapper.openingBalances(
        balanceToday: {'Ravi': 200},
        documents: plan.documents,
        payments: plan.payments,
      );
      // Only bill 1 (100) is imported; bill 2 stays inside the opening.
      expect(opening['Ravi'], 100);
    });
  });
}
