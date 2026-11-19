import 'package:billing_baba/features/parties/application/party_ledger_service.dart';
import 'package:billing_baba/features/parties/models/party_ledger_model.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

/// True when the party has receivable or payable balance (not settled at zero).
bool partyHasNonZeroOutstanding({
  required PartyModel party,
  PartyLedgerSummaryModel? summary,
  Map<String, double>? outstandingIndex,
}) {
  final outstanding = resolvePartyLedgerOutstanding(
    party: party,
    summary: summary,
    outstandingIndex: outstandingIndex,
  );
  return outstanding.abs() >= 0.005;
}

/// Primary signed outstanding: live ledger summary when loaded, else index/cache.
double resolvePartyLedgerOutstanding({
  required PartyModel party,
  PartyLedgerSummaryModel? summary,
  Map<String, double>? outstandingIndex,
}) {
  if (summary != null) return summary.outstanding;
  return projectedPartyBalance(party, outstandingIndex);
}

/// Amount still to collect (Vyapar-style), for reminders and receivable filters.
double resolvePartyReceivableAmount({
  required PartyModel party,
  PartyLedgerSummaryModel? summary,
  Map<String, double>? outstandingIndex,
}) {
  if (summary != null) {
    return summary.receiveAmount;
  }
  return partyReceivableAmount(party, outstandingIndex);
}

/// Ledger-projected outstanding for a party (local Drift index when available).
double projectedPartyBalance(
  PartyModel party,
  Map<String, double>? outstandingIndex,
) {
  if (outstandingIndex != null) {
    return outstandingIndex[party.id] ?? party.openingBalance;
  }
  // Offline-first: never use API `party.balance` — it lags local sales/payments.
  return party.openingBalance;
}

/// Sidebar amount for one party; prefers the open ledger over the bulk index.
double partyListDisplayBalance({
  required WidgetRef ref,
  required PartyModel party,
  required String? selectedPartyId,
  Map<String, double>? outstandingIndex,
}) {
  if (party.id == selectedPartyId) {
    final summary = ref.watch(partyLedgerProvider(party.id)).value?.summary;
    if (summary != null) return summary.outstanding;
  }
  return projectedPartyBalance(party, outstandingIndex);
}

/// Vyapar-style amount still to collect from the party (positive outstanding only).
double partyReceivableAmount(
  PartyModel party,
  Map<String, double>? outstandingIndex,
) {
  final outstanding = projectedPartyBalance(party, outstandingIndex);
  return outstanding > 0 ? outstanding : 0;
}

/// Amount still to pay the party (for payable reminders and filters).
double resolvePartyPayableAmount({
  required PartyModel party,
  PartyLedgerSummaryModel? summary,
  Map<String, double>? outstandingIndex,
}) {
  if (summary != null) {
    return summary.payableAmount;
  }
  return partyPayableAmount(party, outstandingIndex);
}

/// Vyapar-style amount still to pay to the party (payable opening + bills, net).
double partyPayableAmount(
  PartyModel party,
  Map<String, double>? outstandingIndex,
) {
  final outstanding = projectedPartyBalance(party, outstandingIndex);
  return outstanding < 0 ? outstanding.abs() : 0;
}
