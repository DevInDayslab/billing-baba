import 'dart:isolate';
import 'dart:typed_data';

import 'package:billing_baba/features/utilities/data/vyapar_backup_reader.dart';
import 'package:justkawal_excel_updated/justkawal_excel_updated.dart';

/// Reads the ledger list TallyPrime exports to Excel (Gateway of Tally ›
/// Display More Reports › List of Accounts › Export, or the "Ledgers"
/// import template), and turns its customers and suppliers into the same
/// shape a Vyapar backup gives, so both share one import flow.
///
/// Columns are found by their header, so extra or reordered columns do not
/// matter. Only ledgers under Sundry Debtors (customers) and Sundry
/// Creditors (suppliers) are parties; banks, tax, sales and other ledgers
/// are listed as not imported.
abstract final class TallyLedgerReader {
  static Future<VyaparBackup> read(Uint8List bytes) =>
      Isolate.run(() => parse(bytes));

  /// Synchronous parse, for tests.
  static VyaparBackup parse(List<int> bytes) {
    final Excel excel;
    try {
      excel = Excel.decodeBytes(bytes);
    } on Object {
      throw const VyaparBackupException(_notTallyMessage);
    }

    for (final sheet in excel.tables.values) {
      final rows = [
        for (final row in sheet.rows) [for (final cell in row) _text(cell)],
      ];
      final headerIndex = rows.indexWhere(_isHeader);
      if (headerIndex < 0) continue;
      return _readLedgers(rows, headerIndex);
    }
    throw const VyaparBackupException(_notTallyMessage);
  }

  static const _notTallyMessage =
      'This is not a Tally ledger list. In Tally, open the list of ledgers, '
      'export it to Excel (.xlsx), then pick that file here.';

  static bool _isHeader(List<String> row) {
    final headers = row.map(_key).toList();
    return (headers.contains('name') || headers.contains('ledger name')) &&
        headers.any((h) => h == 'group name' || h == 'under' || h == 'group');
  }

  static VyaparBackup _readLedgers(List<List<String>> rows, int headerIndex) {
    final columns = _Columns(rows[headerIndex].map(_key).toList());
    final ledgers = <_Ledger>[];

    for (final row in rows.skip(headerIndex + 1)) {
      String at(int? column) =>
          column == null || column >= row.length ? '' : row[column].trim();

      final name = at(columns.name);
      if (name.isEmpty) {
        // A row without a name continues the ledger above: Tally puts each
        // extra address line (and each pending bill) on its own row.
        final line = at(columns.address);
        if (ledgers.isNotEmpty && line.isNotEmpty) {
          ledgers.last.addressLines.add(line);
        }
        continue;
      }

      ledgers.add(
        _Ledger(
          name: name,
          group: at(columns.group),
          balance: _signed(at(columns.balance), at(columns.drCr)),
          gstin: at(columns.gstin).toUpperCase(),
          state: at(columns.state),
          pincode: at(columns.pincode),
          phone: at(columns.mobile),
          email: at(columns.email),
          creditLimit: _number(at(columns.creditLimit)),
          addressLines: [
            if (at(columns.address).isNotEmpty) at(columns.address),
          ],
        ),
      );
    }

    final parties = <VyaparParty>[];
    final skipped = <VyaparSkipped>[];
    for (final ledger in ledgers) {
      final type = _partyType(ledger.group);
      if (type == null) {
        skipped.add(VyaparSkipped(ledger.name, _skipReason(ledger.group)));
        continue;
      }
      final address = [
        ...ledger.addressLines,
        if (ledger.pincode.isNotEmpty) ledger.pincode,
      ].join(', ');
      parties.add(
        VyaparParty(
          name: ledger.name,
          partyType: type,
          phone: ledger.phone,
          email: ledger.email,
          gstin: ledger.gstin,
          state: ledger.state,
          billingAddress: address,
          shippingAddress: '',
          balance: ledger.balance,
          creditLimit: ledger.creditLimit > 0 ? ledger.creditLimit : null,
        ),
      );
    }

    return VyaparBackup(
      companyName: '',
      parties: parties,
      items: const [],
      skippedItems: skipped,
    );
  }

  /// Customers sit under Sundry Debtors and suppliers under Sundry
  /// Creditors (or a group the user made with those words in its name).
  static String? _partyType(String group) {
    final lower = group.toLowerCase();
    if (lower.contains('debtor')) return 'customer';
    if (lower.contains('creditor')) return 'supplier';
    return null;
  }

  static String _skipReason(String group) {
    final lower = group.toLowerCase();
    if (lower.contains('bank') || lower.contains('cash')) {
      return 'Bank or cash account';
    }
    if (lower.contains('duties') || lower.contains('tax')) return 'Tax ledger';
    if (group.isEmpty) return 'No group in Tally';
    return 'Not a customer or supplier ($group)';
  }

  /// Dr is money to receive (+), Cr money to pay (-). Without Dr/Cr the
  /// amount keeps its own sign.
  static double _signed(String amount, String drCr) {
    final value = _number(amount).abs();
    final side = drCr.trim().toLowerCase();
    if (side.startsWith('cr')) return -value;
    if (side.startsWith('dr')) return value;
    return _number(amount);
  }

  static double _number(String raw) =>
      double.tryParse(raw.replaceAll(',', '').trim()) ?? 0;

  static String _key(String header) =>
      header.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  static String _text(Data? cell) => switch (cell?.value) {
    null => '',
    final TextCellValue v => v.value.toString().trim(),
    final IntCellValue v => v.value.toString(),
    final DoubleCellValue v =>
      v.value == v.value.roundToDouble()
          ? v.value.toInt().toString()
          : v.value.toString(),
    final value => value.toString().trim(),
  };
}

class _Columns {
  _Columns(List<String> headers)
    : name = _find(headers, (h) => h == 'name' || h == 'ledger name'),
      group = _find(
        headers,
        (h) => h == 'group name' || h == 'under' || h == 'group',
      ),
      balance = _find(
        headers,
        (h) => h.contains('opening balance') && !h.contains('dr/cr'),
      ),
      drCr = _find(
        headers,
        (h) => h.contains('opening balance') && h.contains('dr/cr'),
      ),
      address = _find(headers, (h) => h == 'address' || h == 'address 1'),
      state = _find(headers, (h) => h == 'state' || h.endsWith('state name')),
      pincode = _find(headers, (h) => h == 'pincode' || h == 'pin code'),
      gstin = _find(headers, (h) => h.contains('gstin')),
      mobile = _find(
        headers,
        (h) => h.contains('mobile') || h == 'phone' || h.contains('phone no'),
      ),
      email = _find(headers, (h) => h.contains('e-mail') || h == 'email'),
      creditLimit = _find(headers, (h) => h.contains('credit limit'));

  final int? name;
  final int? group;
  final int? balance;
  final int? drCr;
  final int? address;
  final int? state;
  final int? pincode;
  final int? gstin;
  final int? mobile;
  final int? email;
  final int? creditLimit;

  static int? _find(List<String> headers, bool Function(String) test) {
    final index = headers.indexWhere(test);
    return index < 0 ? null : index;
  }
}

class _Ledger {
  _Ledger({
    required this.name,
    required this.group,
    required this.balance,
    required this.gstin,
    required this.state,
    required this.pincode,
    required this.phone,
    required this.email,
    required this.creditLimit,
    required this.addressLines,
  });

  final String name;
  final String group;
  final double balance;
  final String gstin;
  final String state;
  final String pincode;
  final String phone;
  final String email;
  final double creditLimit;
  final List<String> addressLines;
}
