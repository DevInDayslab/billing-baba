import 'package:billing_baba/features/parties/data/party_payment_ledger_local_sync.dart';
import 'package:billing_baba/features/parties/models/party_timeline_row.dart';
import 'package:billing_baba/features/parties/utils/party_timeline_utils.dart';

/// Net effect of one timeline row on signed party outstanding (debit − credit).
double partyTimelineLedgerDelta(PartyTimelineRow row) {
  final total = row.total;

  final type = row.sourceType.toLowerCase();
  if (type == PartyPaymentLedgerLocalSync.paymentInDocumentType ||
      type == 'payment_in' ||
      row.type.toLowerCase().contains('payment in')) {
    return -total;
  }
  if (row.sourceType == PartyPaymentLedgerLocalSync.paymentOutDocumentType) {
    return total;
  }
  if (row.sourceType == 'sales_return') {
    return -total;
  }
  if (row.sourceType == 'purchase_return') {
    return total;
  }
  if (isReceivableSalesDocument(row.sourceType)) {
    return row.balance;
  }
  if (payablePurchaseDocumentTypes.contains(row.sourceType)) {
    return -row.balance;
  }
  return 0;
}

/// Assigns chronological running balance to each row's [PartyTimelineRow.balance].
List<PartyTimelineRow> applyPartyTimelineRunningBalances({
  required double openingBalance,
  required List<PartyTimelineRow> rows,
}) {
  if (rows.isEmpty) return rows;

  final chronological = List<PartyTimelineRow>.from(rows)
    ..sort((a, b) {
      final dateCompare = a.documentDate.compareTo(b.documentDate);
      if (dateCompare != 0) return dateCompare;
      return a.createdAt.compareTo(b.createdAt);
    });

  final runningById = <String, double>{};
  var running = openingBalance;
  for (final row in chronological) {
    running += partyTimelineLedgerDelta(row);
    runningById[row.id] = running;
  }

  return [
    for (final row in rows)
      PartyTimelineRow(
        id: row.id,
        source: row.source,
        sourceType: row.sourceType,
        type: row.type,
        referenceId: row.referenceId,
        referenceType: row.referenceType,
        referenceNumber: row.referenceNumber,
        createdAt: row.createdAt,
        documentDate: row.documentDate,
        dueDate: row.dueDate,
        total: row.total,
        balance: runningById[row.id] ?? row.balance,
        status: row.status,
        paymentStatus: row.paymentStatus,
        direction: row.direction,
      ),
  ];
}