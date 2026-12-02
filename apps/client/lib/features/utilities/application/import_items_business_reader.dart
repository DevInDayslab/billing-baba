import 'package:billing_baba/features/app_lock/presentation/company_passcode_gate.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_list_entry.dart';
import 'package:billing_baba/features/inventory/application/inventory_service.dart';
import 'package:billing_baba/features/utilities/application/import_items_from_business_mapper.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reads the items of [entry] from this device's local data.
///
/// The session is never switched, so the UI stays where it is. A locked
/// business asks for its passcode first; returns null when that is denied.
Future<SourceItemsSnapshot?> readItemsFromBusiness(
  BuildContext context,
  WidgetRef ref, {
  required CompanyListEntry entry,
}) async {
  final passcode = await confirmCompanyPasscode(
    context,
    businessId: entry.id,
    companyName: entry.name,
  );
  if (passcode == CompanyPasscodeResult.denied) return null;

  final service = await ref.read(inventoryServiceProvider.future);
  final items = await service.loadCachedItemsOfBusiness(entry.id);
  return SourceItemsSnapshot(items: items);
}
