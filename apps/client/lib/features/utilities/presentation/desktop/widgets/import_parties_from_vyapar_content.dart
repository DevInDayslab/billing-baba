import 'package:billing_baba/core/network/api_validation_exception.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/application/party_groups_provider.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/utilities/application/import_from_vyapar_mapper.dart';
import 'package:billing_baba/features/utilities/application/import_parties_commit.dart';
import 'package:billing_baba/features/utilities/data/vyapar_backup_reader.dart';
import 'package:billing_baba/features/utilities/models/import_item_preview_row.dart';
import 'package:billing_baba/features/utilities/models/import_party_preview_row.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_from_business_shell.dart'
    show ImportStatusSetter;
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_from_vyapar_shell.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_parties_result_dialog.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_select_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Desktop flow: pick a Vyapar backup, choose parties, import.
class ImportPartiesFromVyaparContent extends ConsumerWidget {
  const ImportPartiesFromVyaparContent({required this.onBack, super.key});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ImportFromVyaparShell(
      title: 'Import Parties From Vyapar',
      noun: 'parties',
      countOf: (backup) => backup.parties.length,
      skippedOf: (_) => const [],
      onBack: onBack,
      errorMessage: (error) => switch (error) {
        ApiValidationException() => error.message,
        PartyException() => error.message,
        _ => null,
      },
      run: (context, backup, setStatus) =>
          _run(context, ref, backup, setStatus),
    );
  }

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    VyaparBackup backup,
    ImportStatusSetter setStatus,
  ) async {
    final existing = await ref.read(allPartiesListProvider.future);
    if (!context.mounted) return;

    // Only masters come across, so each balance in the backup becomes the
    // opening balance as of when the backup was taken.
    final asOf = backup.savedAt ?? DateTime.now();
    final businessState = ref.read(businessProfileProvider).asData?.value.state;
    // Same default group as a party added by hand.
    final generalGroup =
        ref
            .read(partyGroupsProvider)
            .map((group) => group.name)
            .where((name) => name.toLowerCase() == 'general')
            .firstOrNull ??
        '';
    final rows = await showImportSelectDialog<ImportPartyPreviewRow>(
      context,
      title: 'Select parties to import',
      optionLabel: 'Import balances (to receive / to pay)',
      searchHint: 'Search by name or mobile',
      initialOption: true,
      buildEntries: ({required option}) => [
        for (final row in buildVyaparPartyImportRows(
          backup: backup,
          existingParties: existing,
          includeBalances: option,
          asOf: asOf,
          businessState: businessState,
          partyGroup: generalGroup,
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
      subtitle: [
        if (row.mobile.isNotEmpty && row.mobile != '-') row.mobile,
        if (valid) row.typeLabel,
        if (row.issueMessage != null) row.issueMessage!,
      ].join(' • '),
      selectable: valid,
      trailingText: amount == 0
          ? null
          : '${amount > 0 ? 'To receive' : 'To pay'} '
                '${amount.abs().toStringAsFixed(2)}',
      trailingPositive: amount > 0,
    );
  }
}
