import 'package:billing_baba/features/purchases/data/purchase_document_payload_builder.dart';
import 'package:billing_baba/features/purchases/models/purchase_bill_form_model.dart';
import 'package:billing_baba/features/purchases/models/purchase_document_draft_input.dart';
import 'package:billing_baba/features/purchases/purchase_constants.dart';
import 'package:billing_baba/features/sales/data/sales_document_payload_builder.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/models/sales_document_draft_input.dart';
import 'package:billing_baba/features/sales/sales_constants.dart';
import 'package:billing_baba/features/utilities/data/vyapar_backup_reader.dart';
import 'package:billing_baba/shared/documents/document_line_id.dart';
import 'package:billing_baba/features/utilities/data/vyapar_history.dart';
import 'package:flutter/material.dart';

/// Turns Vyapar bills into the app's drafts, and works out the opening
/// balances and stock that make today's figures match Vyapar once the bills
/// are in.
abstract final class VyaparHistoryMapper {
  static bool isSales(VyaparDocument d) =>
      d.kind == VyaparDocumentKind.sale ||
      d.kind == VyaparDocumentKind.saleReturn;

  static SalesDocumentDraftInput salesDraft(
    VyaparDocument d, {
    required String? partyId,
    required int index,
  }) {
    final isReturn = d.kind == VyaparDocumentKind.saleReturn;
    return SalesDocumentDraftInput(
      documentType: isReturn
          ? SalesDocumentType.salesReturn
          : SalesDocumentType.taxInvoice,
      documentSeries: isReturn
          ? SalesConstants.creditNoteSeries
          : SalesConstants.defaultDocumentSeries,
      partyId: partyId,
      documentDate: d.date,
      documentTime: const TimeOfDay(hour: 12, minute: 0),
      notes: _notes(d),
      requestedDocumentNumber: d.number.isEmpty ? null : d.number,
      items: [
        for (final (i, line) in d.lines.indexed)
          SaleLineItem(
            id: newDocumentLineId(),
            itemName: line.itemName,
            qty: line.quantity,
            freeQty: line.freeQuantity,
            pricePerUnit: line.unitPrice,
            discountPercent: line.discountPercent,
            taxPercent: line.taxPercent,
          ),
      ],
    );
  }

  static PurchaseDocumentDraftInput purchaseDraft(
    VyaparDocument d, {
    required String? partyId,
    required int index,
  }) {
    final isReturn = d.kind == VyaparDocumentKind.purchaseReturn;
    return PurchaseDocumentDraftInput(
      documentType: isReturn
          ? PurchaseDocumentType.purchaseReturn
          : PurchaseDocumentType.purchaseBill,
      documentSeries: isReturn
          ? PurchaseConstants.purchaseReturnSeries
          : PurchaseConstants.purchaseBillSeries,
      partyId: partyId,
      documentDate: d.date,
      documentTime: const TimeOfDay(hour: 12, minute: 0),
      supplierInvoiceNumber: d.number.isEmpty ? null : d.number,
      notes: _notes(d),
      items: [
        for (final (i, line) in d.lines.indexed)
          // Purchase lines only add tax to tax-inclusive prices, and have no
          // discount, so carry the discounted price with tax in it.
          PurchaseLineItem(
            id: newDocumentLineId(),
            itemName: line.itemName,
            qty: line.quantity,
            freeQty: line.freeQuantity,
            pricePerUnit: line.netUnitPrice * (1 + line.taxPercent / 100),
            priceIsTaxInclusive: line.taxPercent > 0,
            taxPercent: line.taxPercent,
          ),
      ],
    );
  }

  /// The bill total the app will save for [d].
  static double appTotal(VyaparDocument d) {
    final String total;
    if (isSales(d)) {
      total = computeSalesTotals(
        items: salesDraft(d, partyId: null, index: 0).items,
        taxOption: 'NONE',
      ).totalAmount;
    } else {
      total = computePurchaseTotals(
        purchaseDraft(d, partyId: null, index: 0).items,
      ).totalAmount;
    }
    return double.tryParse(total) ?? d.total;
  }

  /// Paid at the time, capped at the app's total.
  static double paidAt(VyaparDocument d) {
    final total = appTotal(d);
    return d.paidAmount > total ? total : d.paidAmount;
  }

  /// What a bill does to the party's balance (+ to receive, - to pay).
  static double balanceEffect(VyaparDocument d) {
    final unpaid = appTotal(d) - paidAt(d);
    return d.kind.isReceivable ? unpaid : -unpaid;
  }

  static double paymentEffect(VyaparPayment p) =>
      p.isReceived ? -p.amount : p.amount;

  /// Opening balance per party name, so that opening + imported bills and
  /// payments = Vyapar's balance today.
  static Map<String, double> openingBalances({
    required Map<String, double> balanceToday,
    required List<VyaparDocument> documents,
    required List<VyaparPayment> payments,
  }) {
    final result = Map<String, double>.of(balanceToday);
    for (final d in documents) {
      result[d.partyName] = (result[d.partyName] ?? 0) - balanceEffect(d);
    }
    for (final p in payments) {
      result[p.partyName] = (result[p.partyName] ?? 0) - paymentEffect(p);
    }
    return {for (final e in result.entries) e.key: _round(e.value)};
  }

  /// Opening stock per item name: stock today less what the imported bills
  /// moved, never below zero.
  static Map<String, double> openingStock({
    required Map<String, double> stockToday,
    required List<VyaparDocument> documents,
  }) {
    final result = Map<String, double>.of(stockToday);
    for (final d in documents) {
      final sign = d.kind.addsStock ? 1 : -1;
      for (final line in d.lines) {
        final moved = line.quantity + line.freeQuantity;
        result[line.itemName] = (result[line.itemName] ?? 0) - sign * moved;
      }
    }
    return {
      for (final e in result.entries) e.key: e.value < 0 ? 0 : _round(e.value),
    };
  }

  static String? _notes(VyaparDocument d) {
    final parts = [
      if (d.notes.isNotEmpty) d.notes,
      if (d.number.isNotEmpty)
        'Vyapar ${d.kind.label.toLowerCase()} ${d.number}',
    ];
    return parts.isEmpty ? null : parts.join('\n');
  }

  static double _round(double v) => (v * 100).roundToDouble() / 100;

  /// The backup as the masters import should see it when bills and
  /// payments come across too: balances and stock wound back to before the
  /// first bill, and switched-off items that bills use brought in.
  static VyaparBackup withHistory(VyaparBackup backup) {
    final balances = openingBalances(
      balanceToday: {for (final p in backup.parties) p.name: p.balance},
      documents: backup.documents,
      payments: backup.payments,
    );
    final used = {
      for (final d in backup.documents)
        for (final l in d.lines) l.itemName,
    };
    final items = [
      ...backup.items,
      for (final i in backup.inactiveItems)
        if (used.contains(i.name)) i,
    ];
    final stock = openingStock(
      stockToday: {for (final i in items) i.name: i.stock},
      documents: backup.documents,
    );
    return VyaparBackup(
      companyName: backup.companyName,
      savedAt: backup.savedAt,
      parties: [
        for (final p in backup.parties)
          p.copyWith(balance: balances[p.name] ?? p.balance),
      ],
      items: [
        for (final i in items)
          i.isService ? i : i.copyWith(stock: stock[i.name] ?? i.stock),
      ],
      skippedItems: backup.skippedItems,
      documents: backup.documents,
      payments: backup.payments,
      skippedHistory: backup.skippedHistory,
    );
  }

  /// Openings are dated the day before the first bill or payment, so the
  /// ledger reads in order.
  static DateTime? openingDate(VyaparBackup backup) {
    final dates = [
      for (final d in backup.documents) d.date,
      for (final p in backup.payments) p.date,
    ];
    if (dates.isEmpty) return null;
    final first = dates.reduce((a, b) => a.isBefore(b) ? a : b);
    return DateTime(first.year, first.month, first.day - 1);
  }

  /// Which bills and payments can come across, decided before anything is
  /// saved so the openings only take back what will really be imported.
  ///
  /// A bill comes across only when its party and every item on it are
  /// being created now. A party or item already in the company keeps its
  /// own balance and stock, so its bills would count twice (this also makes
  /// a second run of the same import add nothing). Repeated bill numbers
  /// get a suffix, since the app keeps numbers unique.
  static HistoryPlan plan({
    required List<VyaparDocument> documents,
    required List<VyaparPayment> payments,
    required Set<String> newParties,
    required Set<String> newItems,
  }) {
    String key(String name) => name.trim().toLowerCase();
    final parties = {for (final p in newParties) key(p)};
    final items = {for (final i in newItems) key(i)};
    final skipped = <VyaparSkipped>[];
    final kept = <VyaparDocument>[];
    final used = <(VyaparDocumentKind, String), int>{};

    for (final d in documents) {
      final label = [
        d.kind.singular,
        if (d.number.isNotEmpty) d.number,
        if (d.partyName.isNotEmpty) '(${d.partyName})',
      ].join(' ');
      if (d.partyName.isNotEmpty && !parties.contains(key(d.partyName))) {
        skipped.add(VyaparSkipped(label, _notNew('party', d.partyName)));
        continue;
      }
      final missing = d.lines
          .map((l) => l.itemName)
          .where((n) => !items.contains(key(n)))
          .toSet();
      if (missing.isNotEmpty) {
        skipped.add(VyaparSkipped(label, _notNew('item', missing.join(', '))));
        continue;
      }
      var number = d.number;
      if (number.isNotEmpty) {
        final seen = used[(d.kind, number.toLowerCase())] ?? 0;
        used[(d.kind, number.toLowerCase())] = seen + 1;
        if (seen > 0) number = '$number-${seen + 1}';
      }
      kept.add(number == d.number ? d : d.withNumber(number));
    }

    final keptPayments = <VyaparPayment>[];
    for (final p in payments) {
      if (parties.contains(key(p.partyName))) {
        keptPayments.add(p);
      } else {
        final kind = p.isReceived ? 'Payment in' : 'Payment out';
        skipped.add(
          VyaparSkipped(
            '$kind ${p.amount.toStringAsFixed(2)} (${p.partyName})',
            _notNew('party', p.partyName),
          ),
        );
      }
    }
    return HistoryPlan(
      documents: kept,
      payments: keptPayments,
      skipped: skipped,
    );
  }

  static String _notNew(String what, String name) =>
      '$what $name is already in this company or could not be added, '
      'so its balance is left as it is';
}

class HistoryPlan {
  const HistoryPlan({
    required this.documents,
    required this.payments,
    required this.skipped,
  });

  final List<VyaparDocument> documents;
  final List<VyaparPayment> payments;
  final List<VyaparSkipped> skipped;
}
