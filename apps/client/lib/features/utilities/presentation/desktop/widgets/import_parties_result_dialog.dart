import 'package:billing_baba/features/utilities/models/import_party_preview_row.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_result_dialog.dart';
import 'package:flutter/material.dart';

/// Summary shown after a party import finishes (Excel and other-business flows).
Future<void> showImportPartiesResultDialog(
  BuildContext context,
  ImportPartiesResult result,
) {
  return showImportResultDialog(
    context,
    successCount: result.successCount,
    failedCount: result.failedCount,
    errors: result.errors,
    noun: 'party',
    pluralNoun: 'parties',
  );
}
