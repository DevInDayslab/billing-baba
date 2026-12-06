import 'dart:isolate';
import 'dart:typed_data';

import 'package:billing_baba/features/utilities/data/tally_ledger_reader.dart';
import 'package:billing_baba/features/utilities/data/vyapar_backup_reader.dart';
import 'package:billing_baba/features/utilities/data/vyapar_history.dart';
import 'package:billing_baba/features/utilities/data/xlsx_rows.dart';

/// Reads what TallyPrime exports to Excel and turns it into the same shape
/// a Vyapar backup gives, so every app shares one import flow.
///
/// Takes one or more workbooks at once:
/// - a ledger list (customers and suppliers with opening balances), and
/// - voucher exports: Sales, POS, Purchase, Credit Note, Debit Note,
///   Receipt and Payment, in Tally's voucher layout (a voucher starts on
///   the row with its date; the rows below it carry its other ledgers and
///   items).
///
/// Party balances come out as "today" (opening + vouchers), and stock as
/// what the vouchers moved, which is what the history import expects: it
/// winds both back to openings dated before the first voucher.
abstract final class TallyReader {
  static Future<VyaparBackup> readAll(List<Uint8List> files) =>
      Isolate.run(() => parseAll(files));

  static Future<VyaparBackup> read(Uint8List bytes) => readAll([bytes]);

  /// Synchronous parse, for tests.
  static VyaparBackup parseAll(List<List<int>> files) {
    final ledgerBackups = <VyaparBackup>[];
    final vouchers = <_Voucher>[];
    var recognised = false;

    for (final bytes in files) {
      final Map<String, List<List<String>>> sheets;
      try {
        sheets = XlsxRows.read(bytes);
      } on FormatException {
        throw const VyaparBackupException(_notTallyMessage);
      }
      for (final text in sheets.values) {
        final voucherHeader = text.indexWhere(_isVoucherHeader);
        if (voucherHeader >= 0) {
          recognised = true;
          vouchers.addAll(_readVouchers(text, voucherHeader));
        }
      }
      // A ledger list is read by the ledger reader; a workbook that is not
      // one simply adds nothing here.
      try {
        ledgerBackups.add(TallyLedgerReader.parse(bytes));
        recognised = true;
      } on VyaparBackupException {
        // Not a ledger list.
      }
    }

    if (!recognised) throw const VyaparBackupException(_notTallyMessage);
    return _build(ledgerBackups, _withoutRepeats(vouchers));
  }

  /// The same voucher often sits in more than one export (the Day Book and
  /// the sales register, say). Keep one copy of each: the one that says the
  /// most, preferring a POS copy that records what was paid.
  static List<_Voucher> _withoutRepeats(List<_Voucher> vouchers) {
    final kept = <String, _Voucher>{};
    final order = <String>[];
    var unnumbered = 0;
    for (final v in vouchers) {
      final kind = _kindOf(v.type);
      final id = v.number.trim().isEmpty
          ? 'row:${unnumbered++}'
          : '${kind?.name ?? v.type.toLowerCase()}|${v.number.trim()}|'
                '${v.date?.toIso8601String() ?? ''}';
      final previous = kept[id];
      if (previous == null) {
        kept[id] = v;
        order.add(id);
      } else if (_richness(v) > _richness(previous)) {
        kept[id] = v;
      }
    }
    return [for (final id in order) kept[id]!];
  }

  static double _richness(_Voucher v) =>
      (v.posPaid > 0 ? 1000 : 0) + v.items.length * 10.0 + v.ledgers.length;

  static const _notTallyMessage =
      'These are not Tally exports. In TallyPrime, export the list of '
      'ledgers and your vouchers to Excel (.xlsx), then pick those files '
      'here.';

  static bool _isVoucherHeader(List<String> row) {
    final headers = row.map(_key).toSet();
    return headers.contains('voucher date') &&
        headers.contains('voucher type name');
  }

  // ---------------------------------------------------------------------
  // Reading vouchers
  // ---------------------------------------------------------------------

  static List<_Voucher> _readVouchers(
    List<List<String>> text,
    int headerIndex,
  ) {
    final c = _VoucherColumns(text[headerIndex].map(_key).toList());
    final vouchers = <_Voucher>[];

    for (var r = headerIndex + 1; r < text.length; r++) {
      final row = text[r];
      String at(int? column) =>
          column == null || column >= row.length ? '' : row[column].trim();

      final dateText = at(c.date);
      if (dateText.isNotEmpty) {
        final date = _date(dateText);
        vouchers.add(
          _Voucher(
            row: r + 1,
            date: date,
            type: at(c.type),
            number: at(c.number),
            gstin: at(c.gstin).toUpperCase(),
            state: at(c.state),
            address: at(c.address),
            narration: at(c.narration),
            posPaid: [
              for (final column in c.posAmounts) _number(at(column)),
            ].fold(0, (a, b) => a + b),
          ),
        );
      } else if (vouchers.isEmpty) {
        continue;
      } else if (at(c.address).isNotEmpty && vouchers.last.address.isEmpty) {
        vouchers.last.address = at(c.address);
      }
      final voucher = vouchers.last;

      final ledger = at(c.ledger);
      if (ledger.isNotEmpty) {
        voucher.ledgers.add(
          _LedgerLine(
            ledger,
            _number(at(c.ledgerAmount)).abs(),
            isDebit: at(c.drCr).toLowerCase().startsWith('dr'),
          ),
        );
      }
      final item = at(c.item);
      if (item.isNotEmpty) {
        final quantity = _number(at(c.quantity));
        final rate = _number(at(c.rate));
        final amount = _number(at(c.itemAmount));
        voucher.items.add(
          _ItemLine(
            name: item,
            quantity: quantity == 0 ? 1 : quantity,
            rate: rate == 0 && quantity != 0 ? amount / quantity : rate,
            amount: amount == 0 ? quantity * rate : amount,
            unit: at(c.unit),
            discountPercent: _number(at(c.discount)),
          ),
        );
      }
    }
    return vouchers;
  }

  // ---------------------------------------------------------------------
  // Turning vouchers into bills and payments
  // ---------------------------------------------------------------------

  static VyaparBackup _build(
    List<VyaparBackup> ledgerBackups,
    List<_Voucher> vouchers,
  ) {
    final parties = <String, VyaparParty>{};
    String key(String name) => name.trim().toLowerCase();
    for (final backup in ledgerBackups) {
      for (final p in backup.parties) {
        parties.putIfAbsent(key(p.name), () => p);
      }
    }
    final skipped = <VyaparSkipped>[
      for (final backup in ledgerBackups) ...backup.skippedItems,
    ];

    final documents = <VyaparDocument>[];
    final payments = <VyaparPayment>[];
    final history = <VyaparSkipped>[];
    // Effect on each party's balance (+ to receive), Tally's own figures.
    final effect = <String, double>{};
    final items = <String, _ItemMaster>{};

    void ensureParty(String name, String type, _Voucher v) {
      if (name.isEmpty) return;
      final existing = parties[key(name)];
      if (existing == null) {
        parties[key(name)] = VyaparParty(
          name: name,
          partyType: type,
          phone: '',
          email: '',
          gstin: v.gstin,
          state: v.state,
          billingAddress: v.address,
          shippingAddress: '',
          balance: 0,
          creditLimit: null,
        );
      } else if (existing.partyType != type && existing.partyType != 'both') {
        parties[key(name)] = VyaparParty(
          name: existing.name,
          partyType: 'both',
          phone: existing.phone,
          email: existing.email,
          gstin: existing.gstin.isEmpty ? v.gstin : existing.gstin,
          state: existing.state.isEmpty ? v.state : existing.state,
          billingAddress: existing.billingAddress.isEmpty
              ? v.address
              : existing.billingAddress,
          shippingAddress: existing.shippingAddress,
          balance: existing.balance,
          creditLimit: existing.creditLimit,
        );
      }
    }

    void addEffect(String name, double amount) {
      if (name.isEmpty) return;
      effect[key(name)] = (effect[key(name)] ?? 0) + amount;
    }

    for (final v in vouchers) {
      final label = [
        if (v.type.isNotEmpty) v.type else 'Voucher',
        if (v.number.isNotEmpty) v.number,
      ].join(' ');
      if (v.date == null) {
        history.add(VyaparSkipped(label, 'No date (row ${v.row})'));
        continue;
      }
      final date = v.date!;
      final kind = _kindOf(v.type);

      if (kind == _Kind.receipt || kind == _Kind.payment) {
        final received = kind == _Kind.receipt;
        // The party is credited on a receipt and debited on a payment;
        // the other side is the cash or bank account.
        final party = v.ledgers.firstWhere(
          (l) => l.isDebit != received && !_isMoneyAccount(l.name),
          orElse: () => const _LedgerLine('', 0, isDebit: false),
        );
        if (party.name.isEmpty || party.amount <= 0) {
          history.add(VyaparSkipped(label, 'No customer or supplier on it'));
          continue;
        }
        final money = v.ledgers.where((l) => _isMoneyAccount(l.name));
        ensureParty(party.name, received ? 'customer' : 'supplier', v);
        payments.add(
          VyaparPayment(
            isReceived: received,
            partyName: party.name,
            date: date,
            amount: party.amount,
            paymentMode: money.isEmpty ? 'other' : _modeOf(money.first.name),
            reference: v.number,
            notes: v.narration,
          ),
        );
        addEffect(party.name, received ? -party.amount : party.amount);
        continue;
      }

      final docKind = switch (kind) {
        _Kind.sale => VyaparDocumentKind.sale,
        _Kind.purchase => VyaparDocumentKind.purchase,
        _Kind.saleReturn => VyaparDocumentKind.saleReturn,
        _Kind.purchaseReturn => VyaparDocumentKind.purchaseReturn,
        _ => null,
      };
      if (docKind == null) {
        history.add(
          VyaparSkipped(
            label,
            'Only sales, purchases, returns, receipts and payments come '
            'across',
          ),
        );
        continue;
      }

      // The party is debited on a sale or purchase return, credited on a
      // purchase or sale return.
      final partyOnDebit = docKind.isReceivable;
      // A POS voucher names its party on a row with no amount or side.
      final partyLine = v.ledgers.firstWhere(
        (l) =>
            !_isBookLedger(l.name) &&
            (l.isDebit == partyOnDebit || l.amount == 0),
        orElse: () => const _LedgerLine('', 0, isDebit: false),
      );
      final itemsTotal = v.items.fold<double>(0, (s, i) => s + i.amount);
      final tax = v.ledgers
          .where((l) => _isTaxLedger(l.name))
          .fold<double>(0, (s, l) => s + l.amount);
      final roundOff = v.ledgers
          .where((l) => _isRoundOff(l.name))
          .fold<double>(
            0,
            // Round-off sits on the same side as the sale or purchase
            // account when it adds to the bill.
            (s, l) => s + (l.isDebit == partyOnDebit ? -l.amount : l.amount),
          );
      final walkIn = partyLine.name.isEmpty || _isMoneyAccount(partyLine.name);
      final total = partyLine.amount > 0
          ? partyLine.amount
          : itemsTotal + tax + roundOff;
      final partyName = walkIn ? '' : partyLine.name;
      final paid = walkIn ? total : (v.posPaid > total ? total : v.posPaid);

      if (walkIn && !docKind.allowsNoParty) {
        history.add(VyaparSkipped(label, 'No supplier on it'));
        continue;
      }
      if (v.items.isEmpty) {
        // An accounting-only voucher has no items to bill. Its amount
        // still belongs in the party's balance, so it stays in the
        // opening balance instead.
        history.add(
          VyaparSkipped(
            label,
            'No items on it, so it is counted in the opening balance',
          ),
        );
        if (!walkIn) {
          final unpaid = total - paid;
          addEffect(partyName, docKind.isReceivable ? unpaid : -unpaid);
          ensureParty(
            partyName,
            docKind.isReceivable ? 'customer' : 'supplier',
            v,
          );
        }
        continue;
      }

      final taxPercent = _gstRate(tax, itemsTotal);
      final lines = [
        for (final i in v.items)
          VyaparDocumentLine(
            itemName: i.name,
            quantity: i.quantity,
            unitPrice: i.rate,
            discountAmount: _round(
              (i.quantity * i.rate - i.amount).clamp(0, double.infinity),
            ),
            taxPercent: taxPercent,
          ),
      ];
      for (final i in v.items) {
        final master = items.putIfAbsent(
          key(i.name),
          () => _ItemMaster(i.name, i.unit),
        );
        master.taxPercent ??= taxPercent;
        if (docKind == VyaparDocumentKind.sale ||
            docKind == VyaparDocumentKind.saleReturn) {
          master.salePrice = i.rate;
        } else {
          master.purchasePrice = i.rate;
        }
        master.stock += docKind.addsStock ? i.quantity : -i.quantity;
      }

      if (!walkIn) {
        ensureParty(
          partyName,
          docKind == VyaparDocumentKind.sale ||
                  docKind == VyaparDocumentKind.saleReturn
              ? 'customer'
              : 'supplier',
          v,
        );
        final unpaid = total - paid;
        addEffect(partyName, docKind.isReceivable ? unpaid : -unpaid);
      }
      documents.add(
        VyaparDocument(
          kind: docKind,
          partyName: partyName,
          date: date,
          number: v.number,
          lines: lines,
          total: _round(total),
          paidAmount: _round(paid),
          paymentMode: 'cash',
          notes: v.narration,
        ),
      );
    }

    documents.sort((a, b) => a.date.compareTo(b.date));
    payments.sort((a, b) => a.date.compareTo(b.date));

    return VyaparBackup(
      companyName: '',
      parties: [
        for (final p in parties.values)
          VyaparParty(
            name: p.name,
            partyType: p.partyType,
            phone: p.phone,
            email: p.email,
            gstin: p.gstin,
            state: p.state,
            billingAddress: p.billingAddress,
            shippingAddress: p.shippingAddress,
            // Opening from the ledger list plus what the vouchers did.
            balance: _round(p.balance + (effect[key(p.name)] ?? 0)),
            creditLimit: p.creditLimit,
          ),
      ],
      items: [
        for (final m in items.values)
          VyaparItem(
            name: m.name,
            isService: false,
            code: '',
            salePrice: m.salePrice,
            purchasePrice: m.purchasePrice,
            mrp: 0,
            taxPercent: m.taxPercent,
            unit: m.unit,
            hsnSac: '',
            // Tally's exports carry no stock figure, only what the
            // vouchers moved. The import winds this back to an opening
            // before the first voucher; never going below zero means what
            // was sold is taken to have been in stock.
            stock: m.stock < 0 ? 0 : m.stock,
            description: '',
          ),
      ],
      skippedItems: skipped,
      documents: documents,
      payments: payments,
      skippedHistory: history,
    );
  }

  static _Kind? _kindOf(String type) {
    final t = type.toLowerCase();
    if (t.contains('credit note')) return _Kind.saleReturn;
    if (t.contains('debit note')) return _Kind.purchaseReturn;
    if (t.contains('receipt')) return _Kind.receipt;
    if (t.contains('payment')) return _Kind.payment;
    if (t.contains('purchase')) return _Kind.purchase;
    if (t.contains('sale') || t.contains('pos')) return _Kind.sale;
    return null;
  }

  static bool _isTaxLedger(String name) => RegExp(
    r'\b(cgst|sgst|utgst|igst|cess|gst|tax)\b',
    caseSensitive: false,
  ).hasMatch(name);

  static bool _isRoundOff(String name) =>
      name.toLowerCase().replaceAll(' ', '').contains('roundoff') ||
      name.toLowerCase().contains('rounding');

  static bool _isMoneyAccount(String name) {
    final n = name.toLowerCase();
    return n == 'cash' ||
        n.startsWith('cash ') ||
        n.endsWith(' cash') ||
        n.contains('bank') ||
        n.contains('petty cash');
  }

  /// Sales, purchase, tax, round-off and discount accounts: the other side
  /// of a bill, never its party.
  static bool _isBookLedger(String name) {
    final n = name.toLowerCase();
    return _isTaxLedger(name) ||
        _isRoundOff(name) ||
        n.startsWith('sales') ||
        n.startsWith('sale ') ||
        n == 'sale' ||
        n.startsWith('purchase') ||
        n.contains('discount') ||
        n.contains('freight') ||
        n.contains('packing');
  }

  static String _modeOf(String ledger) =>
      ledger.toLowerCase().contains('cash') ? 'cash' : 'bank_transfer';

  /// Tax as a percent of the items, snapped to the GST slab it rounds to.
  static double _gstRate(double tax, double taxable) {
    if (tax <= 0 || taxable <= 0) return 0;
    final rate = tax / taxable * 100;
    const slabs = [0.25, 1.5, 3, 5, 6, 12, 18, 28, 40];
    for (final slab in slabs) {
      if ((rate - slab).abs() < 0.05) return slab.toDouble();
    }
    return _round(rate);
  }

  // ---------------------------------------------------------------------
  // Cells
  // ---------------------------------------------------------------------

  static DateTime? _date(String text) {
    final serial = double.tryParse(text);
    if (serial != null && serial > 20000 && serial < 80000) {
      // Excel's day count from 30 Dec 1899.
      final d = DateTime(1899, 12, 30).add(Duration(days: serial.floor()));
      return DateTime(d.year, d.month, d.day);
    }
    return _parseDateText(text);
  }

  static const _months = {
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'may': 5,
    'jun': 6,
    'jul': 7,
    'aug': 8,
    'sep': 9,
    'oct': 10,
    'nov': 11,
    'dec': 12,
  };

  /// 1-Apr-2023, 01-04-2023, 01/04/23, 2023-04-01 (Indian day-first order).
  static DateTime? _parseDateText(String text) {
    final parts = text.trim().split(RegExp(r'[-/. ]+'));
    if (parts.length != 3) return null;
    int? year;
    int? month;
    int? day;
    if (parts[0].length == 4) {
      year = int.tryParse(parts[0]);
      month = int.tryParse(parts[1]);
      day = int.tryParse(parts[2]);
    } else {
      day = int.tryParse(parts[0]);
      month =
          int.tryParse(parts[1]) ??
          _months[parts[1].toLowerCase().padRight(3).substring(0, 3)];
      year = int.tryParse(parts[2]);
      if (year != null && year < 100) year += 2000;
    }
    if (year == null || month == null || day == null) return null;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    return DateTime(year, month, day);
  }

  static double _number(String raw) =>
      double.tryParse(raw.replaceAll(',', '').trim()) ?? 0;

  static double _round(double v) => (v * 100).roundToDouble() / 100;

  static String _key(String header) => header
      .toLowerCase()
      .replaceAll(' ', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

enum _Kind { sale, purchase, saleReturn, purchaseReturn, receipt, payment }

class _VoucherColumns {
  _VoucherColumns(List<String> h)
    : date = _find(h, (x) => x == 'voucher date'),
      type = _find(h, (x) => x == 'voucher type name'),
      number = _find(h, (x) => x == 'voucher number'),
      ledger = _find(h, (x) => x == 'ledger name'),
      ledgerAmount = _find(h, (x) => x == 'ledger amount'),
      drCr = _find(h, (x) => x == 'ledger amount dr/cr'),
      item = _find(h, (x) => x == 'item name'),
      quantity =
          _find(h, (x) => x == 'billed quantity') ??
          _find(h, (x) => x == 'actual quantity'),
      rate = _find(h, (x) => x == 'item rate'),
      unit = _find(h, (x) => x == 'item rate per' || x == 'quantity uom'),
      itemAmount = _find(h, (x) => x == 'item amount'),
      discount = _find(h, (x) => x == 'disc%' || x == 'discount %'),
      gstin = _find(h, (x) => x.contains('gstin')),
      state = _find(
        h,
        (x) => x == 'buyer/supplier - state' || x == 'party state',
      ),
      address = _find(h, (x) => x == 'buyer/supplier - address'),
      narration = _find(h, (x) => x == 'voucher narration'),
      posAmounts = [
        for (final (i, x) in h.indexed)
          if (x.startsWith('pos details') &&
              x.endsWith('amount') &&
              !x.contains('gift'))
            i,
      ];

  final int? date;
  final int? type;
  final int? number;
  final int? ledger;
  final int? ledgerAmount;
  final int? drCr;
  final int? item;
  final int? quantity;
  final int? rate;
  final int? unit;
  final int? itemAmount;
  final int? discount;
  final int? gstin;
  final int? state;
  final int? address;
  final int? narration;

  /// Cash, card and cheque collected at a POS counter.
  final List<int> posAmounts;

  static int? _find(List<String> headers, bool Function(String) test) {
    final index = headers.indexWhere(test);
    return index < 0 ? null : index;
  }
}

class _Voucher {
  _Voucher({
    required this.row,
    required this.date,
    required this.type,
    required this.number,
    required this.gstin,
    required this.state,
    required this.address,
    required this.narration,
    required this.posPaid,
  });

  final int row;
  final DateTime? date;
  final String type;
  final String number;
  final String gstin;
  final String state;
  String address;
  final String narration;
  final double posPaid;
  final List<_LedgerLine> ledgers = [];
  final List<_ItemLine> items = [];
}

class _LedgerLine {
  const _LedgerLine(this.name, this.amount, {required this.isDebit});

  final String name;
  final double amount;
  final bool isDebit;
}

class _ItemLine {
  const _ItemLine({
    required this.name,
    required this.quantity,
    required this.rate,
    required this.amount,
    required this.unit,
    required this.discountPercent,
  });

  final String name;
  final double quantity;
  final double rate;
  final double amount;
  final String unit;
  final double discountPercent;
}

class _ItemMaster {
  _ItemMaster(this.name, this.unit);

  final String name;
  final String unit;
  double salePrice = 0;
  double purchasePrice = 0;
  double? taxPercent;
  double stock = 0;
}
