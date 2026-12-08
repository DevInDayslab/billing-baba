import 'package:billing_baba/features/export/application/adapters/party_export_adapter.dart';
import 'package:billing_baba/features/export/models/export_request.dart';
import 'package:billing_baba/features/export/presentation/desktop/widgets/export_actions.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/application/party_groups_provider.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_export_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// "Export Parties": pick fields and format, then export every party.
Future<void> startPartiesExport(BuildContext context, WidgetRef ref) async {
  final parties = await ref.read(allPartiesListProvider.future);
  if (!context.mounted) return;
  if (parties.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('No parties to export'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return;
  }
  final choice = await showPartyExportFormatDialog(
    context,
    partyCount: parties.length,
    parties: parties,
  );
  if (choice == null || !context.mounted) return;
  final ids = choice.partyIds;
  final sheet = buildPartyExportSheet(
    parties: ids == null
        ? parties
        : [
            for (final p in parties)
              if (ids.contains(p.id)) p,
          ],
    registry: ref.read(partyGroupsProvider),
    fields: choice.fields,
  );
  switch (choice.format) {
    case PartyExportFormat.excel:
      await ExportActions.exportXlsx(
        context,
        sheet: sheet,
        filenameBase: allPartiesExportFilename,
      );
    case PartyExportFormat.csv:
      await ExportActions.exportCsv(
        context,
        sheet: sheet,
        filenameBase: allPartiesExportFilename,
      );
    case PartyExportFormat.share:
      await ExportActions.share(
        context,
        ExportRequest.xlsxSingle(
          sheet: sheet,
          filenameBase: allPartiesExportFilename,
        ),
      );
  }
}
