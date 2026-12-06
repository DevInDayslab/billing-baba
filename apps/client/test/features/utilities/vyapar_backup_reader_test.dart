import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:billing_baba/features/utilities/application/import_from_vyapar_mapper.dart';
import 'package:billing_baba/features/utilities/data/vyapar_backup_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

/// A small Vyapar database with the tables and columns the reader uses.
Uint8List _vyaparDatabase() {
  final dir = Directory.systemTemp.createTempSync('vyapar_test_');
  final path = '${dir.path}/test.vyp';
  final db = sqlite3.open(path)
    ..execute('''
      CREATE TABLE kb_firms (firm_id INTEGER, firm_name TEXT);
      INSERT INTO kb_firms VALUES (1, 'Sharma Stores');

      CREATE TABLE kb_names (
        name_id INTEGER, full_name TEXT, phone_number TEXT, email TEXT,
        amount REAL, address TEXT, name_type INTEGER,
        name_gstin_number TEXT, name_state TEXT, name_shipping_address TEXT,
        credit_limit REAL, credit_limit_enabled INTEGER);
      INSERT INTO kb_names VALUES
        (1, 'Ravi Traders', '09876543210', 'ravi@example.com', 1500, 'MG Road',
         1, '07ABCDE1234F1Z5', 'Delhi', '', 20000, 1),
        (2, 'Kumar Supplies', '+91 98765 43211', '', -800, '', 1, '', '', '',
         0, 0),
        (3, 'Never Billed Payable', '', '', -50, '', 1, '', '', '', 0, 0),
        (4, 'Rent', '', '', 0, '', 2, '', '', '', 0, 0);

      CREATE TABLE kb_transactions (txn_id INTEGER, txn_name_id INTEGER,
        txn_type INTEGER, txn_date_modified TEXT);
      INSERT INTO kb_transactions VALUES
        (1, 1, 1, '2026-07-20 10:00:00'),
        (2, 2, 2, '2026-07-26 03:56:13'),
        (3, 1, 3, '2026-07-01 09:00:00');

      CREATE TABLE kb_tax_code (tax_code_id INTEGER, tax_rate REAL,
        tax_code_type INTEGER, tax_rate_type INTEGER);
      INSERT INTO kb_tax_code VALUES (4, 0, 1, NULL), (16, 18, 1, NULL),
        (21, 18, 0, 3), (22, 9, 0, 1), (23, 9, 0, 2);

      CREATE TABLE kb_item_units (unit_id INTEGER, unit_name TEXT,
        unit_short_name TEXT);
      INSERT INTO kb_item_units VALUES (9, 'KILOGRAMS', 'Kg');

      CREATE TABLE kb_items (
        item_id INTEGER, item_name TEXT, item_sale_unit_price REAL,
        item_purchase_unit_price REAL, item_stock_quantity REAL,
        item_type INTEGER, item_code TEXT, base_unit_id INTEGER,
        item_hsn_sac_code TEXT, item_tax_id INTEGER, item_tax_type INTEGER,
        item_tax_type_purchase INTEGER, item_description TEXT,
        item_is_active INTEGER, item_mrp REAL);
      INSERT INTO kb_items VALUES
        (1, 'Basmati Rice', 120, 95, 40, 1, 'RICE01', 9, '1006', 16, 1, 2,
         'Long grain', 1, 130),
        (2, 'Home Delivery', 50, 0, 0, 3, '', NULL, '9968', NULL, 2, 2, '',
         1, 0),
        (3, 'Office Rent', 0, 0, 0, 2, '', NULL, '', NULL, 2, 2, '', 1, 0),
        (4, 'Delivery Van', 0, 0, 1, 5, '', NULL, '', NULL, 2, 2, '', 1, 0),
        (5, 'Old Sugar', 40, 35, -3, 1, '', 9, '', 4, 2, 2, '', 0, 0),
        (6, 'Oversold Dal', 90, 80, -2, 1, '', 9, '', 4, 2, 2, '', 1, 0),
        (7, 'Ghee', 500, 450, 5, 1, '', 9, '', 22, 2, 2, '', 1, 0),
        (8, 'Paneer', 300, 250, 5, 1, '', 9, '', 23, 2, 2, '', 1, 0),
        (9, 'Butter', 60, 50, 5, 1, '', 9, '', 21, 2, 2, '', 1, 0);
    ''');
  db.close();
  final bytes = File(path).readAsBytesSync();
  dir.deleteSync(recursive: true);
  return bytes;
}

void main() {
  late VyaparBackup backup;

  setUpAll(() async {
    backup = await VyaparBackupReader.read(_vyaparDatabase());
  });

  test('reads the company name', () {
    expect(backup.companyName, 'Sharma Stores');
  });

  test('backup date is the latest change recorded in it', () {
    expect(backup.savedAt, DateTime(2026, 7, 26, 3, 56, 13));
  });

  group('parties', () {
    test('only real parties, not expense categories', () {
      expect(backup.parties.map((p) => p.name), [
        'Ravi Traders',
        'Kumar Supplies',
        'Never Billed Payable',
      ]);
    });

    test('type comes from what the party was billed for', () {
      expect(backup.parties[0].partyType, 'customer');
      expect(backup.parties[1].partyType, 'supplier');
      // No bills: a payable balance means someone we buy from.
      expect(backup.parties[2].partyType, 'supplier');
    });

    test('balance keeps its sign: + to receive, - to pay', () {
      expect(backup.parties[0].balance, 1500);
      expect(backup.parties[1].balance, -800);
    });

    test('credit limit only when switched on in Vyapar', () {
      expect(backup.parties[0].creditLimit, 20000);
      expect(backup.parties[1].creditLimit, isNull);
    });

    test('phone numbers become the 10-digit mobile', () {
      expect(vyaparPhone(backup.parties[0].phone), '9876543210');
      expect(vyaparPhone(backup.parties[1].phone), '9876543211');
    });
  });

  group('items', () {
    test('stock items and services are imported', () {
      expect(backup.items.map((i) => i.name), [
        'Basmati Rice',
        'Home Delivery',
        'Oversold Dal',
        'Ghee',
        'Paneer',
        'Butter',
      ]);
    });

    test('expense items, fixed assets and inactive items are skipped', () {
      expect(
        {for (final s in backup.skippedItems) s.name: s.reason},
        {
          'Office Rent': 'Expense item in Vyapar',
          'Delivery Van': 'Fixed asset in Vyapar',
          'Old Sugar': 'Inactive in Vyapar',
        },
      );
    });

    test('carries prices, GST, unit, HSN, code and tax mode', () {
      final rice = backup.items.first;
      expect(rice.isService, isFalse);
      expect(rice.salePrice, 120);
      expect(rice.purchasePrice, 95);
      expect(rice.mrp, 130);
      expect(rice.taxPercent, 18);
      expect(rice.unit, 'Kg');
      expect(rice.hsnSac, '1006');
      expect(rice.code, 'RICE01');
      expect(rice.stock, 40);
      expect(rice.salePriceIncludesTax, isTrue);
      expect(rice.purchasePriceIncludesTax, isFalse);
    });

    test('services have no stock, no tax set stays empty', () {
      final delivery = backup.items[1];
      expect(delivery.isService, isTrue);
      expect(delivery.stock, 0);
      expect(delivery.taxPercent, isNull);
    });

    test('an SGST or CGST code alone means the full GST rate', () {
      final rate = {for (final i in backup.items) i.name: i.taxPercent};
      expect(rate['Ghee'], 18); // SGST@9%
      expect(rate['Paneer'], 18); // CGST@9%
      expect(rate['Butter'], 18); // IGST@18%
    });

    test('negative stock starts at zero', () {
      expect(backup.items[2].stock, 0);
    });
  });

  test('reads the zipped backup Vyapar saves', () async {
    final archive = Archive()
      ..addFile(ArchiveFile.bytes('x.vyp', _vyaparDatabase()));
    final zipped = Uint8List.fromList(ZipEncoder().encode(archive));

    final fromZip = await VyaparBackupReader.read(zipped);

    expect(fromZip.parties, hasLength(3));
    expect(fromZip.items, hasLength(6));
  });

  test('a file that is not a Vyapar backup is refused clearly', () async {
    await expectLater(
      VyaparBackupReader.read(Uint8List.fromList('hello'.codeUnits)),
      throwsA(
        isA<VyaparBackupException>().having(
          (e) => e.message,
          'message',
          contains('not a Vyapar backup'),
        ),
      ),
    );
  });

  test('another SQLite file is refused', () async {
    final dir = Directory.systemTemp.createTempSync('not_vyapar_');
    final path = '${dir.path}/other.db';
    sqlite3.open(path)
      ..execute('CREATE TABLE notes (id INTEGER)')
      ..close();
    final bytes = File(path).readAsBytesSync();
    dir.deleteSync(recursive: true);

    await expectLater(
      VyaparBackupReader.read(bytes),
      throwsA(isA<VyaparBackupException>()),
    );
  });

  // The real backup lives in the git-ignored integration_samples folder, so
  // this only runs on a machine that has it.
  final sample = Directory('../../integration_samples/vyapar');
  final sampleFiles = sample.existsSync()
      ? sample.listSync().whereType<File>().toList()
      : const <File>[];
  test(
    'reads the real Vyapar sample backup',
    () async {
      final real = await VyaparBackupReader.read(
        sampleFiles.first.readAsBytesSync(),
      );
      expect(real.parties, isNotEmpty);
      expect(real.items, isNotEmpty);
      expect(real.parties.every((p) => p.name.isNotEmpty), isTrue);
    },
    skip: sampleFiles.isEmpty ? 'Vyapar sample not on this machine' : false,
  );
}
