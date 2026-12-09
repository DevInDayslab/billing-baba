import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:billing_baba/features/utilities/data/vyapar_history.dart';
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

  VyaparParty copyWith({double? balance}) => VyaparParty(
    name: name,
    partyType: partyType,
    phone: phone,
    email: email,
    gstin: gstin,
    state: state,
    billingAddress: billingAddress,
    shippingAddress: shippingAddress,
    balance: balance ?? this.balance,
    creditLimit: creditLimit,
  );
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

  VyaparItem copyWith({double? stock}) => VyaparItem(
    name: name,
    isService: isService,
    code: code,
    salePrice: salePrice,
    purchasePrice: purchasePrice,
    mrp: mrp,
    taxPercent: taxPercent,
    unit: unit,
    hsnSac: hsnSac,
    stock: stock ?? this.stock,
    description: description,
    salePriceIncludesTax: salePriceIncludesTax,
    purchasePriceIncludesTax: purchasePriceIncludesTax,
  );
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
    this.inactiveItems = const [],
    this.documents = const [],
    this.payments = const [],
    this.skippedHistory = const [],
  });

  final String companyName;

  /// When the backup was taken: the latest change recorded in it. Balances
  /// and stock are as of this moment. Null when the backup holds no dates.
  final DateTime? savedAt;
  final List<VyaparParty> parties;
  final List<VyaparItem> items;
  final List<VyaparSkipped> skippedItems;

  /// Items switched off in Vyapar. Not offered on their own, but brought
  /// across when an imported bill uses them.
  final List<VyaparItem> inactiveItems;

  /// Sales, purchases and returns, oldest first.
  final List<VyaparDocument> documents;

  /// Payment-In and Payment-Out entries, oldest first.
  final List<VyaparPayment> payments;

  /// Bills and payments that cannot come across, and why.
  final List<VyaparSkipped> skippedHistory;

  /// The same backup with only [documents] and [payments] as its history.
  VyaparBackup withHistory(
    List<VyaparDocument> documents,
    List<VyaparPayment> payments,
  ) => VyaparBackup(
    companyName: companyName,
    savedAt: savedAt,
    parties: parties,
    items: items,
    skippedItems: skippedItems,
    inactiveItems: inactiveItems,
    documents: documents,
    payments: payments,
    skippedHistory: skippedHistory,
  );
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
    final taxRates = _orEmpty(() => _taxRates(db), const <int, double>{});
    final partyNames = {
      for (final row in db.select(
        'SELECT name_id, full_name FROM kb_names WHERE name_type = 1',
      ))
        row['name_id'] as int: _text(row['full_name']),
    };
    final skippedHistory = <VyaparSkipped>[];
    final history = (
      documents: _orEmpty(
        () => _documents(db, partyNames, taxRates, skippedHistory),
        const <VyaparDocument>[],
      ),
      payments: _orEmpty(
        () => _payments(db, partyNames, skippedHistory),
        const <VyaparPayment>[],
      ),
      skipped: skippedHistory,
    );
    return VyaparBackup(
      companyName: _companyName(db),
      savedAt: _savedAt(db),
      parties: _parties(db),
      items: items.items,
      skippedItems: items.skipped,
      inactiveItems: items.inactive,
      documents: history.documents,
      payments: history.payments,
      skippedHistory: history.skipped,
    );
  }

  /// Bills live in tables older or trimmed backups may not have: without
  /// them, parties and items still import.
  static T _orEmpty<T>(T Function() read, T empty) {
    try {
      return read();
    } on SqliteException {
      return empty;
    }
  }

  // Vyapar transaction types for bills and payments.
  static const Map<int, VyaparDocumentKind> _documentKinds = {
    1: VyaparDocumentKind.sale,
    2: VyaparDocumentKind.purchase,
    21: VyaparDocumentKind.saleReturn,
    23: VyaparDocumentKind.purchaseReturn,
  };
  static const _paymentIn = 3;
  static const _paymentOut = 4;

  static Map<int, double> _taxRates(Database db) => {
    for (final row in db.select('SELECT * FROM kb_tax_code'))
      row['tax_code_id'] as int: _gstPercent(row),
  };

  static Map<int, String> _paymentModes(Database db) {
    try {
      return {
        for (final row in db.select('SELECT * FROM kb_paymentTypes'))
          row['paymentType_id'] as int: _paymentMode(
            _text(row['paymentType_type']),
            _text(row['paymentType_name']),
          ),
      };
    } on SqliteException {
      return const {};
    }
  }

  /// Vyapar's payment types (Cash, Cheque, or a named bank account) as the
  /// app's payment modes.
  static String _paymentMode(String type, String name) {
    final kind = type.toUpperCase();
    if (kind == 'CASH') return 'cash';
    if (kind == 'CHEQUE') return 'cheque';
    final lower = name.toLowerCase();
    const upiApps = ['upi', 'gpay', 'google pay', 'phonepe', 'paytm', 'bhim'];
    if (upiApps.any(lower.contains)) return 'upi';
    if (kind == 'BANK') return 'bank_transfer';
    return 'other';
  }

  static DateTime? _date(Object? value) => DateTime.tryParse(_text(value));

  static List<VyaparDocument> _documents(
    Database db,
    Map<int, String> partyNames,
    Map<int, double> taxRates,
    List<VyaparSkipped> skipped,
  ) {
    final itemNames = {
      for (final row in db.select('SELECT item_id, item_name FROM kb_items'))
        row['item_id'] as int: _text(row['item_name']),
    };
    final modes = _paymentModes(db);

    final lines = <int, List<VyaparDocumentLine>>{};
    for (final row in db.select(
      'SELECT * FROM kb_lineitems ORDER BY lineitem_id',
    )) {
      final name = itemNames[row['item_id']];
      if (name == null || name.isEmpty) continue;
      final taxId = row['lineitem_tax_id'] as int?;
      (lines[row['lineitem_txn_id'] as int] ??= []).add(
        VyaparDocumentLine(
          itemName: name,
          quantity: _number(row['quantity']),
          freeQuantity: _number(row['lineitem_free_quantity']),
          unitPrice: _number(row['priceperunit']),
          discountAmount: _number(row['lineitem_discount_amount']),
          taxPercent: taxId == null ? 0 : taxRates[taxId] ?? 0,
        ),
      );
    }

    final kinds = _documentKinds.keys.join(',');
    final documents = <VyaparDocument>[];
    for (final row in db.select(
      'SELECT * FROM kb_transactions WHERE txn_type IN ($kinds) '
      'ORDER BY txn_date, txn_id',
    )) {
      final kind = _documentKinds[row['txn_type']]!;
      final number =
          '${_text(row['txn_invoice_prefix'])}'
          '${_text(row['txn_ref_number_char'])}';
      final party = partyNames[row['txn_name_id']] ?? '';
      final label = [
        kind.singular,
        if (number.isNotEmpty) number,
        if (party.isNotEmpty) '($party)',
      ].join(' ');
      final date = _date(row['txn_date']);
      final docLines = lines[row['txn_id']] ?? const <VyaparDocumentLine>[];
      final total =
          _number(row['txn_cash_amount']) + _number(row['txn_balance_amount']);

      final String? reason;
      if (date == null) {
        reason = 'No date in Vyapar';
      } else if (docLines.isEmpty) {
        reason = 'No items on the bill (amount only)';
      } else if (party.isEmpty && !kind.allowsNoParty) {
        reason = 'No supplier on the bill';
      } else {
        reason = null;
      }
      if (reason != null) {
        skipped.add(VyaparSkipped(label, reason));
        continue;
      }

      documents.add(
        VyaparDocument(
          kind: kind,
          partyName: party,
          date: date!,
          number: number,
          lines: _withBillDiscount(
            docLines,
            _number(row['txn_discount_amount']),
          ),
          total: total,
          paidAmount: _number(row['txn_cash_amount']),
          paymentMode: modes[row['txn_payment_type_id']] ?? 'cash',
          notes: _text(row['txn_description']),
        ),
      );
    }
    return documents;
  }

  /// Spreads a discount given on the whole bill over its lines, in
  /// proportion to each line's amount, since the app's lines hold discount
  /// and the bill does not.
  static List<VyaparDocumentLine> _withBillDiscount(
    List<VyaparDocumentLine> lines,
    double billDiscount,
  ) {
    if (billDiscount <= 0) return lines;
    double net(VyaparDocumentLine l) =>
        l.quantity * l.unitPrice - l.discountAmount;
    final base = lines.fold<double>(0, (sum, l) => sum + net(l));
    if (base <= 0) return lines;
    return [
      for (final l in lines)
        VyaparDocumentLine(
          itemName: l.itemName,
          quantity: l.quantity,
          freeQuantity: l.freeQuantity,
          unitPrice: l.unitPrice,
          discountAmount: l.discountAmount + billDiscount * net(l) / base,
          taxPercent: l.taxPercent,
        ),
    ];
  }

  static List<VyaparPayment> _payments(
    Database db,
    Map<int, String> partyNames,
    List<VyaparSkipped> skipped,
  ) {
    final modes = _paymentModes(db);
    final payments = <VyaparPayment>[];
    for (final row in db.select(
      'SELECT * FROM kb_transactions '
      'WHERE txn_type IN ($_paymentIn, $_paymentOut) '
      'ORDER BY txn_date, txn_id',
    )) {
      final amount = _number(row['txn_cash_amount']);
      if (amount <= 0) continue;
      final isReceived = row['txn_type'] == _paymentIn;
      final party = partyNames[row['txn_name_id']] ?? '';
      final date = _date(row['txn_date']);
      final label =
          '${isReceived ? 'Payment in' : 'Payment out'} '
          '${amount.toStringAsFixed(2)}'
          '${party.isEmpty ? '' : ' ($party)'}';
      if (party.isEmpty) {
        skipped.add(VyaparSkipped(label, 'No party on the payment'));
        continue;
      }
      if (date == null) {
        skipped.add(VyaparSkipped(label, 'No date in Vyapar'));
        continue;
      }
      payments.add(
        VyaparPayment(
          isReceived: isReceived,
          partyName: party,
          date: date,
          amount: amount,
          paymentMode: modes[row['txn_payment_type_id']] ?? 'cash',
          reference: _text(row['txn_ref_number_char']),
          notes: _text(row['txn_description']),
        ),
      );
    }
    return payments;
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

  static ({
    List<VyaparItem> items,
    List<VyaparItem> inactive,
    List<VyaparSkipped> skipped,
  })
  _items(Database db) {
    final taxRates = _orEmpty(() => _taxRates(db), const <int, double>{});
    final units = <int, String>{
      for (final row in db.select(
        'SELECT unit_id, unit_short_name, unit_name FROM kb_item_units',
      ))
        row['unit_id'] as int: _text(row['unit_short_name']).isNotEmpty
            ? _text(row['unit_short_name'])
            : _text(row['unit_name']),
    };

    final items = <VyaparItem>[];
    final inactive = <VyaparItem>[];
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
      final isActive = (row['item_is_active'] as int? ?? 1) != 0;
      if (!isActive) {
        skipped.add(VyaparSkipped(name, 'Inactive in Vyapar'));
      }
      final isService = type == _itemTypeService;
      final taxId = row['item_tax_id'] as int?;
      final stock = _number(row['item_stock_quantity']);
      (isActive ? items : inactive).add(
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
    return (items: items, inactive: inactive, skipped: skipped);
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
