import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

/// A party as Vyapar holds it today.
class VyaparParty {
  const VyaparParty({
    required this.name,
    required this.partyType,
    required this.phone,
    required this.email,
    required this.gstin,
    required this.state,
    required this.billingAddress,
    required this.shippingAddress,
    required this.balance,
    required this.creditLimit,
  });

  final String name;

  /// `customer`, `supplier` or `both`, from what the party was used for.
  final String partyType;
  final String phone;
  final String email;
  final String gstin;
  final String state;
  final String billingAddress;
  final String shippingAddress;

  /// Current balance: positive is to receive, negative is to pay (the same
  /// sign Billing Baba uses).
  final double balance;
  final double? creditLimit;
}

/// An item as Vyapar holds it today.
class VyaparItem {
  const VyaparItem({
    required this.name,
    required this.isService,
    required this.code,
    required this.salePrice,
    required this.purchasePrice,
    required this.mrp,
    required this.taxPercent,
    required this.unit,
    required this.hsnSac,
    required this.stock,
    required this.description,
    this.salePriceIncludesTax = false,
    this.purchasePriceIncludesTax = false,
  });

  final String name;
  final bool isService;
  final String code;
  final double salePrice;
  final double purchasePrice;
  final double mrp;

  /// Total GST percent, or null when the item has no tax set.
  final double? taxPercent;

  /// Vyapar's short unit name (for example `Kg`, `Pcs`), or empty.
  final String unit;
  final String hsnSac;

  /// Stock in hand today (products only).
  final double stock;
  final String description;

  /// Vyapar marks each price as with or without tax.
  final bool salePriceIncludesTax;
  final bool purchasePriceIncludesTax;
}

/// Something in the backup that is not imported, and why.
class VyaparSkipped {
  const VyaparSkipped(this.name, this.reason);

  final String name;
  final String reason;
}

class VyaparBackup {
  const VyaparBackup({
    required this.companyName,
    required this.parties,
    required this.items,
    required this.skippedItems,
    this.savedAt,
  });

  final String companyName;

  /// When the backup was taken: the latest change recorded in it. Balances
  /// and stock are as of this moment. Null when the backup holds no dates.
  final DateTime? savedAt;
  final List<VyaparParty> parties;
  final List<VyaparItem> items;
  final List<VyaparSkipped> skippedItems;
}

class VyaparBackupException implements Exception {
  const VyaparBackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Reads a Vyapar backup: the `.vyb`/`.vyp.zip` file Vyapar saves, or the
/// `.vyp` database inside it.
///
/// Only masters are read (parties and items, with today's balances and
/// stock). The file is opened read-only from a temporary copy that is
/// deleted afterwards.
abstract final class VyaparBackupReader {
  // Vyapar item types. Expense items and fixed assets are not things a
  // business sells, so they are not imported as items.
  static const _itemTypeProduct = 1;
  static const _itemTypeExpense = 2;
  static const _itemTypeService = 3;
  static const _itemTypeFixedAsset = 5;

  // `item_tax_type`: 1 means the price includes tax, 2 that it does not.
  static const _priceWithTax = 1;

  // Vyapar transaction types that show whether a party buys or sells.
  static const _salesTypes = [1, 3, 21]; // sale, payment in, sale return
  static const _purchaseTypes = [2, 4, 23]; // purchase, payment out, return

  /// Unzips and reads on a background isolate: a backup of a few years can
  /// be tens of megabytes, and the screen must not freeze meanwhile.
  static Future<VyaparBackup> read(Uint8List bytes) =>
      Isolate.run(() => _read(bytes));

  static VyaparBackup _read(Uint8List bytes) {
    final database = _extractDatabase(bytes);
    final dir = Directory.systemTemp.createTempSync('vyapar_import_');
    final file = File(p.join(dir.path, 'backup.vyp'));
    try {
      file.writeAsBytesSync(database, flush: true);
      final db = _open(file.path);
      try {
        return _readAll(db);
      } finally {
        db.close();
      }
    } finally {
      dir.deleteSync(recursive: true);
    }
  }

  static Uint8List _extractDatabase(Uint8List bytes) {
    if (_isSqlite(bytes)) return bytes;
    if (_isZip(bytes)) {
      final Archive archive;
      try {
        archive = ZipDecoder().decodeBytes(bytes);
      } on Object {
        throw const VyaparBackupException(
          'This backup file is damaged and cannot be opened.',
        );
      }
      for (final entry in archive.files) {
        if (!entry.isFile) continue;
        final content = entry.readBytes();
        if (content != null && _isSqlite(content)) return content;
      }
    }
    throw const VyaparBackupException(
      'This is not a Vyapar backup. In Vyapar, go to Backup & Restore and '
      'choose "Backup to computer", then pick that file here.',
    );
  }

  static Database _open(String path) {
    final Database db;
    try {
      db = sqlite3.open(path, mode: OpenMode.readOnly);
    } on SqliteException {
      throw const VyaparBackupException(
        'This backup file is damaged and cannot be opened.',
      );
    }
    final tables = {
      for (final row in db.select(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      ))
        row['name'] as String,
    };
    if (!tables.containsAll(const ['kb_names', 'kb_items'])) {
      db.close();
      throw const VyaparBackupException(
        'This is not a Vyapar backup. Pick the file Vyapar saved with '
        '"Backup to computer".',
      );
    }
    return db;
  }

  static VyaparBackup _readAll(Database db) {
    final items = _items(db);
    return VyaparBackup(
      companyName: _companyName(db),
      savedAt: _savedAt(db),
      parties: _parties(db),
      items: items.items,
      skippedItems: items.skipped,
    );
  }

  static String _companyName(Database db) {
    try {
      final rows = db.select(
        'SELECT firm_name FROM kb_firms ORDER BY firm_id LIMIT 1',
      );
      if (rows.isNotEmpty) return _text(rows.first['firm_name']);
    } on SqliteException {
      // Older backups: no firm table. The name is only shown to the user.
    }
    return '';
  }

  static DateTime? _savedAt(Database db) {
    // Vyapar writes dates as `yyyy-MM-dd HH:mm:ss` local time.
    const sources = {
      'kb_transactions': 'txn_date_modified',
      'kb_names': 'date_modified',
      'kb_items': 'item_date_modified',
    };
    DateTime? latest;
    for (final MapEntry(key: table, value: column) in sources.entries) {
      try {
        final rows = db.select('SELECT MAX($column) AS latest FROM $table');
        final value = DateTime.tryParse(_text(rows.first['latest']));
        if (value != null && (latest == null || value.isAfter(latest))) {
          latest = value;
        }
      } on SqliteException {
        // Column missing in this Vyapar version; use the others.
      }
    }
    return latest;
  }

  static List<VyaparParty> _parties(Database db) {
    final roles = <int, ({bool sells, bool buys})>{};
    for (final row in db.select(
      'SELECT txn_name_id AS id, '
      'MAX(txn_type IN (${_salesTypes.join(',')})) AS sells, '
      'MAX(txn_type IN (${_purchaseTypes.join(',')})) AS buys '
      'FROM kb_transactions WHERE txn_name_id IS NOT NULL '
      'GROUP BY txn_name_id',
    )) {
      roles[row['id'] as int] = (
        sells: (row['sells'] as int? ?? 0) == 1,
        buys: (row['buys'] as int? ?? 0) == 1,
      );
    }

    // name_type 1 is a party; other types are expense/income categories.
    return [
      for (final row in db.select(
        'SELECT * FROM kb_names WHERE name_type = 1 ORDER BY name_id',
      ))
        if (_text(row['full_name']).isNotEmpty)
          VyaparParty(
            name: _text(row['full_name']),
            partyType: _partyType(
              roles[row['name_id']],
              _number(row['amount']),
            ),
            phone: _text(row['phone_number']),
            email: _text(row['email']),
            gstin: _text(row['name_gstin_number']).toUpperCase(),
            state: _text(row['name_state']),
            billingAddress: _text(row['address']),
            shippingAddress: _text(row['name_shipping_address']),
            balance: _number(row['amount']),
            creditLimit: (row['credit_limit_enabled'] as int? ?? 0) == 1
                ? _number(row['credit_limit'])
                : null,
          ),
    ];
  }

  static String _partyType(({bool sells, bool buys})? role, double balance) {
    if (role != null) {
      if (role.sells && role.buys) return 'both';
      if (role.buys) return 'supplier';
      if (role.sells) return 'customer';
    }
    // Never billed: a payable balance means it is someone we buy from.
    return balance < 0 ? 'supplier' : 'customer';
  }

  static ({List<VyaparItem> items, List<VyaparSkipped> skipped}) _items(
    Database db,
  ) {
    final taxRates = <int, double>{
      for (final row in db.select('SELECT * FROM kb_tax_code'))
        row['tax_code_id'] as int: _gstPercent(row),
    };
    final units = <int, String>{
      for (final row in db.select(
        'SELECT unit_id, unit_short_name, unit_name FROM kb_item_units',
      ))
        row['unit_id'] as int: _text(row['unit_short_name']).isNotEmpty
            ? _text(row['unit_short_name'])
            : _text(row['unit_name']),
    };

    final items = <VyaparItem>[];
    final skipped = <VyaparSkipped>[];
    for (final row in db.select('SELECT * FROM kb_items ORDER BY item_id')) {
      final name = _text(row['item_name']);
      if (name.isEmpty) continue;
      final type = row['item_type'] as int? ?? _itemTypeProduct;
      if (type == _itemTypeExpense) {
        skipped.add(VyaparSkipped(name, 'Expense item in Vyapar'));
        continue;
      }
      if (type == _itemTypeFixedAsset) {
        skipped.add(VyaparSkipped(name, 'Fixed asset in Vyapar'));
        continue;
      }
      if (type != _itemTypeProduct && type != _itemTypeService) {
        skipped.add(VyaparSkipped(name, 'Not a stock item or service'));
        continue;
      }
      if ((row['item_is_active'] as int? ?? 1) == 0) {
        skipped.add(VyaparSkipped(name, 'Inactive in Vyapar'));
        continue;
      }
      final isService = type == _itemTypeService;
      final taxId = row['item_tax_id'] as int?;
      final stock = _number(row['item_stock_quantity']);
      items.add(
        VyaparItem(
          name: name,
          isService: isService,
          code: _text(row['item_code']),
          salePrice: _number(row['item_sale_unit_price']),
          purchasePrice: _number(row['item_purchase_unit_price']),
          mrp: _number(row['item_mrp']),
          taxPercent: taxId == null ? null : taxRates[taxId],
          unit: units[row['base_unit_id']] ?? '',
          hsnSac: _text(row['item_hsn_sac_code']),
          stock: isService || stock < 0 ? 0 : stock,
          description: _text(row['item_description']),
          salePriceIncludesTax: row['item_tax_type'] == _priceWithTax,
          purchasePriceIncludesTax:
              row['item_tax_type_purchase'] == _priceWithTax,
        ),
      );
    }
    return (items: items, skipped: skipped);
  }

  // `tax_code_type` 1 is a GST group (its rate is the total); 0 is a single
  // component, where `tax_rate_type` 1 is SGST and 2 is CGST.
  static const _singleTaxCode = 0;
  static const _sgst = 1;
  static const _cgst = 2;

  /// The total GST an item pays. An item set to a single SGST or CGST code
  /// pays the other half too, so its rate is doubled (SGST@9% is 18% GST).
  static double _gstPercent(Row row) {
    final rate = _number(row['tax_rate']);
    final isHalf =
        row['tax_code_type'] == _singleTaxCode &&
        (row['tax_rate_type'] == _sgst || row['tax_rate_type'] == _cgst);
    return isHalf ? rate * 2 : rate;
  }

  static bool _isSqlite(List<int> bytes) {
    const header = 'SQLite format 3';
    if (bytes.length < header.length) return false;
    for (var i = 0; i < header.length; i++) {
      if (bytes[i] != header.codeUnitAt(i)) return false;
    }
    return true;
  }

  static bool _isZip(List<int> bytes) =>
      bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4B;

  static String _text(Object? value) => (value?.toString() ?? '').trim();

  static double _number(Object? value) => switch (value) {
    final num n => n.toDouble(),
    final String s => double.tryParse(s.trim()) ?? 0,
    _ => 0,
  };
}
