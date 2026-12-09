import 'package:billing_baba/features/export/application/adapters/party_export_adapter.dart';
import 'package:billing_baba/features/export/models/export_request.dart';
import 'package:billing_baba/features/export/presentation/desktop/widgets/export_actions.dart';
import 'package:billing_baba/features/parties/application/party_groups_provider.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_export_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum PartyExportAction { excel, csv, share }

/// Asks which fields to include, then exports [parties] as Excel / CSV or
/// shares the Excel file. Shared by the group list and group detail panels.
Future<void> runPartyExport(
  BuildContext context,
  WidgetRef ref, {
  required PartyExportAction action,
  required List<PartyModel> parties,
  required String label,
}) async {
  if (parties.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('No parties to export'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return;
  }
  final fields = await showPartyExportDialog(
    context,
    actionLabel: switch (action) {
      PartyExportAction.excel => 'Export to Excel',
      PartyExportAction.csv => 'Export to CSV',
      PartyExportAction.share => 'Share',
    },
    partyCount: parties.length,
  );
  if (fields == null || fields.isEmpty || !context.mounted) return;
  final sheet = buildPartyExportSheet(
    parties: parties,
    registry: ref.read(partyGroupsProvider),
    fields: fields,
  );
  final filenameBase = partyExportFilename(label);
  switch (action) {
    case PartyExportAction.excel:
      await ExportActions.exportXlsx(
        context,
        sheet: sheet,
        filenameBase: filenameBase,
      );
    case PartyExportAction.csv:
      await ExportActions.exportCsv(
        context,
        sheet: sheet,
        filenameBase: filenameBase,
      );
    case PartyExportAction.share:
      await ExportActions.share(
        context,
        ExportRequest.xlsxSingle(sheet: sheet, filenameBase: filenameBase),
      );
  }
}
