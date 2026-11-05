import 'package:billing_baba/features/parties/application/device_contact_import_service.dart';
import 'package:billing_baba/features/parties/application/party_import_preview_mapper.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/parties/models/contact_import_row.dart';
import 'package:billing_baba/features/parties/presentation/mobile/widgets/device_contact_multi_picker_sheet.dart';
import 'package:billing_baba/features/utilities/application/import_parties_commit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Bulk import device contacts into parties on the same device.
Future<void> openMobileBulkContactImport(
  BuildContext context,
  WidgetRef ref,
) async {
  final service = ref.read(deviceContactImportServiceProvider);
  if (!service.isSupported) return;

  final permission = await service.requestAccess();
  if (!context.mounted) return;
  if (permission != DeviceContactPermissionResult.granted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Contacts permission is required.')),
    );
    return;
  }

  final picked = await showDeviceContactMultiPickerSheet(context);
  if (picked == null || picked.isEmpty || !context.mounted) return;

  final contacts = picked
      .map(
        (entry) => ContactImportRow(
          displayName: entry.displayName,
          primaryPhone: entry.phones.isNotEmpty ? entry.phones.first : '',
          phones: entry.phones,
          email: entry.email,
          address: entry.address,
        ),
      )
      .toList();

  final parties = ref.read(partyListProvider).asData?.value ?? const [];
  final rows = PartyImportPreviewMapper.fromContactRows(
    contacts: contacts,
    existingParties: parties,
  );
  final result = await commitImportPartyRows(
    ref.read(partyListProvider.notifier),
    rows,
  );
  if (!context.mounted || result == null) return;

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        'Imported ${result.successCount} parties'
        '${result.failedCount > 0 ? ', ${result.failedCount} failed' : ''}.',
      ),
    ),
  );
}
