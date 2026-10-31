import 'package:billing_baba/features/parties/models/party_model.dart';

/// Ledger-projected outstanding for a party (local Drift index when available).
double projectedPartyBalance(
  PartyModel party,
  Map<String, double>? outstandingIndex,
) {
  final projected = outstandingIndex?[party.id];
  if (projected != null) return projected;
  final cachedBalance = party.balance;
  if (cachedBalance != 0) return cachedBalance;
  return party.openingBalance;
}

/// Vyapar-style amount still to collect from the party (positive outstanding only).
double partyReceivableAmount(
  PartyModel party,
  Map<String, double>? outstandingIndex,
) {
  final outstanding = projectedPartyBalance(party, outstandingIndex);
  return outstanding > 0 ? outstanding : 0;
}

/// Vyapar-style amount still to pay to the party (payable opening + bills, net).
double partyPayableAmount(
  PartyModel party,
  Map<String, double>? outstandingIndex,
) {
  final outstanding = projectedPartyBalance(party, outstandingIndex);
  return outstanding < 0 ? outstanding.abs() : 0;
}
