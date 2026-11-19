import 'package:billing_baba/features/parties/application/party_ledger_service.dart';
import 'package:billing_baba/features/purchases/application/purchase_service.dart';
import 'package:billing_baba/features/sales/application/sales_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Mirrors payment in/out into Drift so ledger projection matches payments module.
Future<void> syncPartyLedgerPaymentDocuments(Ref ref) async {
  final salesService = await ref.read(salesServiceProvider.future);
  await salesService.syncReceivedPaymentsForPartyLedger();
  final purchaseService = await ref.read(purchaseServiceProvider.future);
  await purchaseService.syncPaidPaymentsForPartyLedger();
}

/// Mirrors payment in/out from API into Drift, then builds the outstanding index.
///
/// Keeps To Receive / To Pay filters aligned with dashboard and party list UI.
Future<Map<String, double>> fetchSyncedPartyOutstandingIndex(Ref ref) async {
  await syncPartyLedgerPaymentDocuments(ref);
  final ledgerService = await ref.read(partyLedgerServiceProvider.future);
  final businessId = await ref.read(partyLedgerBusinessIdProvider.future);
  return ledgerService.fetchOutstandingIndex(businessId: businessId);
}
