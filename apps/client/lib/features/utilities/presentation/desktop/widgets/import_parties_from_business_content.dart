import 'package:billing_baba/core/network/api_validation_exception.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_list_entry.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/utilities/application/import_parties_business_reader.dart';
import 'package:billing_baba/features/utilities/application/import_parties_commit.dart';
import 'package:billing_baba/features/utilities/application/import_parties_from_business_mapper.dart';
import 'package:billing_baba/features/utilities/models/import_item_preview_row.dart';
import 'package:billing_baba/features/utilities/models/import_party_preview_row.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_from_business_shell.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_parties_result_dialog.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_select_dialog.dart';
import 'package:billing_baba/shared/widgets/desktop_app_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Desktop flow: pick another business, unlock it, choose parties, import.
class ImportPartiesFromBusinessContent extends ConsumerWidget {
  const ImportPartiesFromBusinessContent({required this.onBack, super.key});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ImportFromBusinessShell(
      title: 'Import Parties From Another Business',
      onBack: onBack,
      errorMessage: (error) => switch (error) {
        ApiValidationException() => error.message,
        PartyException() => error.message,
        _ => null,
      },
      run: (context, entry, setStatus) =>
          _run(context, ref, entry, setStatus),
    );
  }

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    CompanyListEntry entry,
    ImportStatusSetter setStatus,
  ) async {
    setStatus('Reading parties from ${entry.name}...');
    // Reads this device's local copy of the business: no session switch.
    final source = await readPartiesFromBusiness(
      context,
      ref,
      entry: entry,
      includeBalances: true,
    );
    if (!context.mounted || source == null) return;

    if (source.parties.isEmpty) {
      DesktopAppToast.show(
        context: context,
        message:
            'No parties found for ${entry.name} on this device. If it is a '
            'business you have not opened here yet, open it once so it syncs.',
        variant: DesktopToastVariant.info,
      );
      return;
    }

    final existing = await ref.read(allPartiesListProvider.future);
    if (!context.mounted) return;

    setStatus(null);
    final rows = await showImportSelectDialog<ImportPartyPreviewRow>(
      context,
      title: 'Select parties from ${entry.name}',
      optionLabel: 'Import balances (to receive / to pay)',
      searchHint: 'Search by name or mobile',
      buildEntries: ({required option}) => [
        for (final row in buildBusinessImportPreviewRows(
          source: source,
          existingParties: existing,
          includeBalances: option,
        ))
          _entryFor(row),
      ],
    );
    if (!context.mounted || rows == null || rows.isEmpty) return;

    setStatus('Importing parties...', progress: 0);
    final result = await commitImportPartyRows(
      ref.read(partyListProvider.notifier),
      rows,
      onProgress: (completed, total) =>
          setStatus('Importing parties...', progress: completed / total),
    );
    if (!context.mounted || result == null) return;

    setStatus(null);
    await showImportPartiesResultDialog(context, result);
    if (context.mounted && result.successCount > 0) onBack();
  }

  ImportSelectEntry<ImportPartyPreviewRow> _entryFor(
    ImportPartyPreviewRow row,
  ) {
    final valid = row.status == ImportRowStatus.valid;
    final amount = double.tryParse(row.openingBalance) ?? 0;
    return ImportSelectEntry(
      key: row.sheetRowNumber,
      payload: row.copyWith(isSelected: true),
      title: row.partyName,
      subtitle: valid
          ? '${row.mobile} • ${row.typeLabel}'
          : '${row.mobile} • ${row.issueMessage ?? ''}',
      selectable: valid,
      trailingText: amount == 0
          ? null
          : '${amount > 0 ? 'To receive' : 'To pay'} '
                '${amount.abs().toStringAsFixed(2)}',
      trailingPositive: amount > 0,
    );
  }
}
