import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:billing_baba/features/utilities/data/jet_database.dart';
import 'package:billing_baba/features/utilities/data/vyapar_backup_reader.dart';
import 'package:billing_baba/features/utilities/data/vyapar_history.dart';

/// Reads a BUSY company backup and turns it into the same shape a Vyapar
/// backup gives, so every app shares one import flow.
///
/// BUSY keeps each company in Access databases: `db.bds` for the company
/// and one `db1YYYY.bds` per financial year. A backup is a zip holding
/// `DATA.ZIP`, which holds those. The latest year is read: it carries the
/// balances brought forward and that year's vouchers.
///
/// Tables used:
/// - `Master1`: groups (type 1), accounts (2), items (6), units (8),
///   states (56); `MasterAddressInfo` for addresses, phones and GSTINs.
/// - `Tran1`: one row per voucher; `Tran2`: its ledger lines (RecType 1),
///   item lines (2) and tax lines (3); `VchGSTSumItemWise`: each item's GST
///   rate; `Folio1.D1`: opening balances.
///
/// In `Tran2` and `Folio1` a debit is negative and a credit positive.
abstract final class BusyBackupReader {
  static Future<VyaparBackup> read(Uint8List bytes) =>
      Isolate.run(() => parse(bytes));

  /// Synchronous parse, for tests.
  static VyaparBackup parse(Uint8List bytes) {
    final files = _databases(bytes, depth: 0);
    if (files.isEmpty) throw const VyaparBackupException(_notBusyMessage);

    final years =
        files.entries
            .where((e) => RegExp(r'db1\d{4}\.bds$').hasMatch(e.key))
            .toList()
          ..sort((a, b) => a.key.compareTo(b.key));
    final yearFile = years.isNotEmpty
        ? years.last.value
        : files.entries
              .firstWhere(
                (e) => e.key.endsWith('.bds') && !e.key.endsWith('/db.bds'),
                orElse: () => files.entries.first,
              )
              .value;

    final BusyTables db;
    try {
      db = JetBusyTables(JetDatabase(yearFile));
    } on FormatException catch (error) {
      throw VyaparBackupException(
        'Could not open the BUSY data (${error.message}).',
      );
    }
    if (!db.hasTable('Master1') || !db.hasTable('Tran1')) {
      throw const VyaparBackupException(_notBusyMessage);
    }

    var companyName = '';
    final companyFile = files.entries
        .where((e) => e.key == 'db.bds' || e.key.endsWith('/db.bds'))
        .firstOrNull;
    if (companyFile != null) {
      try {
        final company = JetDatabase(companyFile.value).rows('Company');
        companyName = (company.firstOrNull?['Name'] as String?) ?? '';
      } on Object {
        // The company name is only shown to the user.
      }
    }
    return fromTables(db, companyName: companyName);
  }

  /// Builds the import from BUSY's tables, however they were read.
  static VyaparBackup fromTables(BusyTables db, {String companyName = ''}) =>
      _BusyImport(db, companyName).build();

  static const _notBusyMessage =
      'This is not a BUSY backup. In BUSY, open the company, choose '
      'Backup Data, then pick the backup file (.zip) here.';

  /// Every `.bds` file in [bytes], looking inside zips (BUSY nests one).
  static Map<String, Uint8List> _databases(
    Uint8List bytes, {
    required int depth,
    String prefix = '',
  }) {
    if (_isJet(bytes)) return {'${prefix}data.bds': bytes};
    if (depth > 2) return const {};
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } on Object {
      return const {};
    }
    final result = <String, Uint8List>{};
    for (final file in archive.files) {
      if (!file.isFile) continue;
      final name = file.name.toLowerCase();
      final content = Uint8List.fromList(file.content);
      if (name.endsWith('.bds') || name.endsWith('.mdb')) {
        if (_isJet(content)) result['$prefix$name'] = content;
      } else if (name.endsWith('.zip')) {
        result.addAll(
          _databases(content, depth: depth + 1, prefix: '$prefix$name/'),
        );
      }
    }
    return result;
  }

  static bool _isJet(Uint8List bytes) =>
      bytes.length > 32 &&
      String.fromCharCodes(bytes.sublist(4, 19)) == 'Standard Jet DB';
}

/// The tables of a BUSY year database: a [JetDatabase], or rows in a test.
abstract interface class BusyTables {
  bool hasTable(String name);
  List<Map<String, Object?>> rows(String table);
}

class _BusyImport {
  _BusyImport(this.db, this.companyName);

  final BusyTables db;
  final String companyName;

  late final Map<int, Map<String, Object?>> masters = {
    for (final m in db.rows('Master1'))
      if (m['Code'] is int) m['Code']! as int: m,
  };

  static const _account = 2;
  static const _item = 6;
  static const _unit = 8;
  static const _state = 56;

  // BUSY's own voucher types for bills.
  static const _purchase = 2;
  static const _saleReturn = 3;
  static const _sale = 9;
  static const _purchaseReturn = 10;

  VyaparBackup build() {
    final addresses = {
      for (final a in db.rows('MasterAddressInfo'))
        if (a['MasterCode'] is int) a['MasterCode']! as int: a,
    };
    final openings = {
      for (final f in db.rows('Folio1'))
        if (f['MasterCode'] is int && f['MasterType'] == _account)
          f['MasterCode']! as int: _num(f['D1']),
    };

    // Ledger lines, item lines and tax lines of each voucher.
    final ledgerLines = <int, List<Map<String, Object?>>>{};
    final itemLines = <int, List<Map<String, Object?>>>{};
    for (final t in db.rows('Tran2')) {
      final code = t['VchCode'];
      if (code is! int) continue;
      switch (t['RecType']) {
        case 1:
          ledgerLines.putIfAbsent(code, () => []).add(t);
        case 2:
          itemLines.putIfAbsent(code, () => []).add(t);
      }
    }
    final gstRates = <(int, int), double>{};
    if (db.hasTable('VchGSTSumItemWise')) {
      for (final g in db.rows('VchGSTSumItemWise')) {
        final code = g['VchCode'];
        final sr = g['ItemSrNo'];
        if (code is int && sr is int) {
          gstRates[(code, sr)] = _num(g['TaxRate']) + _num(g['TaxRate1']);
        }
      }
    }

    final partyCodes = <int>{
      for (final e in masters.entries)
        if (e.value['MasterType'] == _account && _partyType(e.key) != null)
          e.key,
    };

    // Balance effect per party code (+ to receive), from every voucher.
    final balance = <int, double>{
      for (final code in partyCodes) code: -(openings[code] ?? 0),
    };
    final documents = <VyaparDocument>[];
    final payments = <VyaparPayment>[];
    final skipped = <VyaparSkipped>[];
    final itemStock = <int, double>{};
    final itemSalePrice = <int, double>{};
    final itemPurchasePrice = <int, double>{};
    final itemTax = <int, double>{};

    final vouchers = db.rows('Tran1')
      ..sort((a, b) {
        final da = a['Date'] as DateTime?;
        final dbb = b['Date'] as DateTime?;
        if (da == null || dbb == null) return 0;
        return da.compareTo(dbb);
      });

    for (final v in vouchers) {
      final code = v['VchCode'];
      if (code is! int) continue;
      if (v['Cancelled'] == true || v['VchCancelled'] == true) continue;
      final type = v['VchType'];
      final date = v['Date'] as DateTime?;
      final number = (v['VchNo'] as String?)?.trim() ?? '';
      final lines = ledgerLines[code] ?? const [];
      final label = [
        _typeLabel(type),
        if (number.isNotEmpty) number,
      ].join(' ');

      // Every party line moves that party's balance, whatever the voucher.
      for (final l in lines) {
        final party = l['MasterCode1'];
        if (party is int && partyCodes.contains(party)) {
          balance[party] = (balance[party] ?? 0) - _num(l['Value1']);
        }
      }

      if (date == null) {
        skipped.add(VyaparSkipped(label, 'No date'));
        continue;
      }

      final items = itemLines[code] ?? const [];
      final kind = switch (type) {
        _sale => VyaparDocumentKind.sale,
        _purchase => VyaparDocumentKind.purchase,
        _saleReturn => VyaparDocumentKind.saleReturn,
        _purchaseReturn => VyaparDocumentKind.purchaseReturn,
        _ => null,
      };

      if (kind != null && items.isNotEmpty) {
        final doc = _bill(
          kind: kind,
          voucher: v,
          code: code,
          date: date,
          number: number,
          ledger: lines,
          items: items,
          partyCodes: partyCodes,
          gstRates: gstRates,
        );
        if (doc == null) {
          skipped.add(VyaparSkipped(label, 'No supplier on it'));
          continue;
        }
        documents.add(doc);
        for (final i in items) {
          final item = i['MasterCode1'];
          if (item is! int) continue;
          final qty = _quantity(i);
          itemStock[item] =
              (itemStock[item] ?? 0) + (kind.addsStock ? qty : -qty);
          final rate = _amount(i) / qty;
          if (kind == VyaparDocumentKind.sale ||
              kind == VyaparDocumentKind.saleReturn) {
            itemSalePrice[item] = rate;
          } else {
            itemPurchasePrice[item] = rate;
          }
          final tax = gstRates[(code, _int(i['SrNo']))];
          if (tax != null) itemTax.putIfAbsent(item, () => tax);
        }
        continue;
      }

      final payment = _payment(v, date, number, lines, partyCodes);
      if (payment != null) {
        payments.add(payment);
        continue;
      }

      final touchesParty = lines.any(
        (l) => partyCodes.contains(l['MasterCode1']),
      );
      skipped.add(
        VyaparSkipped(
          label,
          touchesParty
              ? 'Not a bill or payment, so it is counted in the opening '
                    'balance'
              : 'Does not involve a customer or supplier',
        ),
      );
    }

    final parties = <VyaparParty>[];
    for (final code in partyCodes) {
      final m = masters[code]!;
      final a = addresses[code] ?? const <String, Object?>{};
      parties.add(
        VyaparParty(
          name: _text(m['Name']),
          partyType: _partyType(code)!,
          phone: _text(a['Mobile']).isNotEmpty
              ? _text(a['Mobile'])
              : _text(a['TelNo']),
          email: _text(a['Email']),
          gstin: _text(a['GSTNo']).toUpperCase(),
          state: _masterName(a['StateCodeLong'], _state),
          billingAddress: _address(a),
          shippingAddress: '',
          balance: _round(balance[code] ?? 0),
          creditLimit: null,
        ),
      );
    }

    final items = <VyaparItem>[];
    for (final e in masters.entries) {
      final m = e.value;
      if (m['MasterType'] != _item) continue;
      final isService = m['B1'] == true;
      final stock = itemStock[e.key] ?? 0;
      items.add(
        VyaparItem(
          name: _text(m['Name']),
          isService: isService,
          code: _text(m['Alias']),
          salePrice: itemSalePrice[e.key] ?? _num(m['D3']),
          purchasePrice: itemPurchasePrice[e.key] ?? _num(m['D4']),
          mrp: _num(m['D2']) > 1 ? _num(m['D2']) : 0,
          taxPercent: itemTax[e.key],
          unit: _unitName(m['CM1']),
          hsnSac: _text(m['HSNCode']),
          // BUSY's opening stock is not read; what the vouchers moved is
          // wound back to an opening before the first one, never below 0.
          stock: isService || stock < 0 ? 0 : stock,
          description: '',
        ),
      );
    }

    documents.sort((a, b) => a.date.compareTo(b.date));
    payments.sort((a, b) => a.date.compareTo(b.date));
    return VyaparBackup(
      companyName: companyName,
      parties: parties,
      items: items,
      skippedItems: const [],
      documents: documents,
      payments: payments,
      skippedHistory: skipped,
    );
  }

  VyaparDocument? _bill({
    required VyaparDocumentKind kind,
    required Map<String, Object?> voucher,
    required int code,
    required DateTime date,
    required String number,
    required List<Map<String, Object?>> ledger,
    required List<Map<String, Object?>> items,
    required Set<int> partyCodes,
    required Map<(int, int), double> gstRates,
  }) {
    final partyCode = voucher['MasterCode1'];
    final isParty = partyCode is int && partyCodes.contains(partyCode);
    if (!isParty && !kind.allowsNoParty) return null;

    final total = _num(voucher['VchAmtBaseCur']).abs();
    // The party's bill line is the one for the whole amount; lines marked
    // B1 settle it (cash, card or cheque taken at the counter).
    var paid = 0.0;
    var mode = 'cash';
    if (isParty) {
      final settle = ledger.where(
        (l) => l['B1'] == true && l['MasterCode1'] == partyCode,
      );
      paid = settle.fold<double>(0, (s, l) => s + _num(l['Value1']).abs());
      final other = ledger.where(
        (l) => l['B1'] == true && l['MasterCode1'] != partyCode,
      );
      if (other.isNotEmpty) mode = _modeOf(other.first['MasterCode1']);
    } else {
      paid = total;
    }
    if (paid > total) paid = total;

    return VyaparDocument(
      kind: kind,
      partyName: isParty ? _text(masters[partyCode]!['Name']) : '',
      date: date,
      number: number,
      lines: [
        for (final i in items)
          VyaparDocumentLine(
            itemName: _masterName(i['MasterCode1'], _item),
            quantity: _quantity(i),
            unitPrice: _round(_amount(i) / _quantity(i)),
            discountAmount: 0,
            taxPercent: gstRates[(code, _int(i['SrNo']))] ?? 0,
          ),
      ],
      total: _round(total),
      paidAmount: _round(paid),
      paymentMode: mode,
    );
  }

  /// A voucher where one party meets only cash or bank accounts.
  VyaparPayment? _payment(
    Map<String, Object?> voucher,
    DateTime date,
    String number,
    List<Map<String, Object?>> lines,
    Set<int> partyCodes,
  ) {
    final partyLines = lines
        .where((l) => partyCodes.contains(l['MasterCode1']))
        .toList();
    if (partyLines.isEmpty) return null;
    final party = partyLines.first['MasterCode1']! as int;
    if (partyLines.any((l) => l['MasterCode1'] != party)) return null;
    final others = lines.where((l) => l['MasterCode1'] != party);
    if (others.isEmpty || !others.every((l) => _isMoney(l['MasterCode1']))) {
      return null;
    }
    // Credit to the party: money received from it.
    final net = partyLines.fold<double>(0, (s, l) => s + _num(l['Value1']));
    if (net == 0) return null;
    return VyaparPayment(
      isReceived: net > 0,
      partyName: _text(masters[party]!['Name']),
      date: date,
      amount: _round(net.abs()),
      paymentMode: _modeOf(others.first['MasterCode1']),
      reference: number,
    );
  }

  /// `customer` under Sundry Debtors, `supplier` under Sundry Creditors.
  String? _partyType(int code) {
    var group = masters[code]?['ParentGrp'];
    final seen = <Object?>{};
    while (group is int && group != 0 && seen.add(group)) {
      final g = masters[group];
      if (g == null) return null;
      final name = _text(g['Name']).toLowerCase();
      if (name.contains('debtor')) return 'customer';
      if (name.contains('creditor')) return 'supplier';
      group = g['ParentGrp'];
    }
    return null;
  }

  /// Cash-in-hand or bank accounts (by their group).
  bool _isMoney(Object? code) {
    var group = code is int ? (masters[code]?['ParentGrp']) : null;
    final seen = <Object?>{};
    while (group is int && group != 0 && seen.add(group)) {
      final name = _text(masters[group]?['Name']).toLowerCase();
      if (name.contains('cash') || name.contains('bank')) return true;
      group = masters[group]?['ParentGrp'];
    }
    return false;
  }

  String _modeOf(Object? accountCode) {
    var group = accountCode is int
        ? (masters[accountCode]?['ParentGrp'])
        : null;
    final seen = <Object?>{};
    while (group is int && group != 0 && seen.add(group)) {
      final name = _text(masters[group]?['Name']).toLowerCase();
      if (name.contains('cash')) return 'cash';
      if (name.contains('bank')) return 'bank_transfer';
      group = masters[group]?['ParentGrp'];
    }
    return 'other';
  }

  String _masterName(Object? code, int type) {
    if (code is! int) return '';
    final m = masters[code];
    if (m == null || m['MasterType'] != type) return '';
    return _text(m['Name']);
  }

  String _unitName(Object? code) {
    final name = _masterName(code, _unit);
    return name == 'N.A.' ? '' : name.replaceAll(RegExp(r'\.$'), '');
  }

  static String _typeLabel(Object? type) => switch (type) {
    _sale => 'Sale',
    _purchase => 'Purchase',
    _saleReturn => 'Sale return',
    _purchaseReturn => 'Purchase return',
    _ => 'Voucher',
  };

  /// Item quantity; services billed by amount alone count as one.
  static double _quantity(Map<String, Object?> line) {
    final q = _num(line['Value1']).abs();
    return q > 0 ? q : 1;
  }

  static double _amount(Map<String, Object?> line) =>
      _num(line['Value3']).abs();

  static double _num(Object? v) => switch (v) {
    final int i => i.toDouble(),
    final double d => d,
    final String s => double.tryParse(s) ?? 0,
    _ => 0,
  };

  static String _address(Map<String, Object?> a) {
    final lines = [
      for (final k in ['Address1', 'Address2', 'Address3', 'Address4'])
        if (_text(a[k]).isNotEmpty) _text(a[k]),
    ];
    final pin = _text(a['PINCode']);
    if (pin.isNotEmpty && !lines.any((l) => l.contains(pin))) lines.add(pin);
    return lines.join(', ');
  }

  static int _int(Object? v) => v is int ? v : 0;

  static String _text(Object? v) => v is String ? v.trim() : '';

  static double _round(double v) => (v * 100).roundToDouble() / 100 + 0.0;
}

/// [BusyTables] over an Access database.
class JetBusyTables implements BusyTables {
  JetBusyTables(this._db);

  final JetDatabase _db;

  @override
  bool hasTable(String name) => _db.hasTable(name);

  @override
  List<Map<String, Object?>> rows(String table) => _db.rows(table);
}
