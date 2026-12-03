import 'package:billing_baba/features/app_lock/presentation/company_passcode_gate.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_list_entry.dart';
import 'package:billing_baba/features/parties/application/party_ledger_service.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/utilities/application/import_parties_from_business_mapper.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reads the parties (and, when [includeBalances], their outstanding balances)
/// of [entry] from this device's local data.
///
/// The session is never switched, so the UI stays where it is. A locked
/// business asks for its passcode first; returns null when that is denied.
Future<SourcePartiesSnapshot?> readPartiesFromBusiness(
  BuildContext context,
  WidgetRef ref, {
  required CompanyListEntry entry,
  required bool includeBalances,
}) async {
  final passcode = await confirmCompanyPasscode(
    context,
    businessId: entry.id,
    companyName: entry.name,
  );
  if (passcode == CompanyPasscodeResult.denied) return null;

  final service = await ref.read(partyServiceProvider.future);
  final parties = await service.loadCachedPartiesOfBusiness(entry.id);

  var outstandingIndex = const <String, double>{};
  if (includeBalances && parties.isNotEmpty) {
    final ledger = await ref.read(partyLedgerServiceProvider.future);
    outstandingIndex = await ledger.fetchOutstandingIndex(businessId: entry.id);
  }

  return SourcePartiesSnapshot(
    parties: parties,
    outstandingIndex: outstandingIndex,
  );
}
