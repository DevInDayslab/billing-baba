import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:flutter/material.dart';

/// Summary shown after an import finishes. [noun] is e.g. `party`/`item` and
/// [pluralNoun] `parties`/`items`.
Future<void> showImportResultDialog(
  BuildContext context, {
  required int successCount,
  required int failedCount,
  required List<String> errors,
  required String noun,
  required String pluralNoun,
}) {
  String label(int count) => count == 1 ? noun : pluralNoun;
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      title: Text(failedCount == 0 ? 'Import Successful' : 'Import Completed'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$successCount ${label(successCount)} imported successfully.'),
          if (failedCount > 0) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              '$failedCount ${label(failedCount)} failed to import.',
              style: const TextStyle(color: inventoryNegativeColor),
            ),
          ],
          if (errors.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            const Text(
              'Errors:',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final error in errors.take(5))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(error, style: const TextStyle(fontSize: 12)),
              ),
          ],
        ],
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
