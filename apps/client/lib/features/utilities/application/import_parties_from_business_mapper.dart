import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/utils/party_projected_balance.dart';
import 'package:billing_baba/features/utilities/application/import_parties_excel_parser.dart';
import 'package:billing_baba/features/utilities/application/import_parties_excel_service.dart';
import 'package:billing_baba/features/utilities/models/import_party_preview_row.dart';

/// Plain data read from another business while its session was active.
class SourcePartiesSnapshot {
  const SourcePartiesSnapshot({
    required this.parties,
    required this.outstandingIndex,
  });

  final List<PartyModel> parties;

  /// Party id -> current outstanding (positive = to receive, negative = to pay).
  final Map<String, double> outstandingIndex;
}

/// Builds import preview rows for parties copied from another business.
///
/// Reuses the Excel flow's duplicate / phone / GSTIN checks. Balances are only
/// carried over when [includeBalances] is true; otherwise every opening
/// balance is `0.00`.
List<ImportPartyPreviewRow> buildBusinessImportPreviewRows({
  required SourcePartiesSnapshot source,
  required List<PartyModel> existingParties,
  required bool includeBalances,
}) {
  final parsed = <ParsedImportPartyExcelRow>[
    for (var i = 0; i < source.parties.length; i++)
      ParsedImportPartyExcelRow(
        sheetRowNumber: i + 1,
        partyName: source.parties[i].name,
        // Stored phones look like "+91 8989898989"; the validator wants the
        // bare 10 digits.
        mobile: PartyModel.normalizePhone(source.parties[i].phone),
        partyType: source.parties[i].partyType,
        email: source.parties[i].email,
        gstin: source.parties[i].gstin,
        state: source.parties[i].state,
        partyGroup: source.parties[i].partyGroup,
        openingBalance: includeBalances
            ? projectedPartyBalance(
                source.parties[i],
                source.outstandingIndex,
              ).toStringAsFixed(2)
            : '0.00',
      ),
  ];
  return ImportPartiesExcelService.buildPreviewRows(
    parsedRows: parsed,
    existingParties: existingParties,
  );
}
