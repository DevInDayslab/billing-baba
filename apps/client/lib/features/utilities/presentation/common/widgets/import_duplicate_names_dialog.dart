import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// What to do with imported rows whose names are already taken.
enum ImportDuplicateNamesChoice { importAsNew, merge }

/// Warns that [conflictCount] selected rows share a name with an existing item
/// or another row, and asks how to import them. Returns null on cancel.
Future<ImportDuplicateNamesChoice?> showImportDuplicateNamesDialog(
  BuildContext context, {
  required int conflictCount,
}) {
  return showDialog<ImportDuplicateNamesChoice>(
    context: context,
    builder: (context) =>
        _ImportDuplicateNamesDialog(conflictCount: conflictCount),
  );
}

class _ImportDuplicateNamesDialog extends StatelessWidget {
  const _ImportDuplicateNamesDialog({required this.conflictCount});

  final int conflictCount;

  @override
  Widget build(BuildContext context) {
    final rowsLabel = conflictCount == 1 ? '1 item' : '$conflictCount items';
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Item names already exist',
                style: AppTypography.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '$rowsLabel in this file have the same name as an item in '
                'your inventory or another row in the file. '
                'Do you still want to continue?',
                style: AppTypography.inter(
                  fontSize: 14,
                  height: 1.4,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              const _OptionNote(
                title: 'Merge',
                body:
                    'Rows with the same name become one item. If the item '
                    'already exists, its sale price, purchase price and HSN '
                    'are updated from the file and the opening quantity is '
                    'added to its stock.',
              ),
              const SizedBox(height: 8),
              const _OptionNote(
                title: 'Import as new',
                body:
                    'Every row is added as a separate item, even if the '
                    'name is the same.',
              ),
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      'Cancel',
                      style: AppTypography.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF667085),
                      ),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => Navigator.of(
                      context,
                    ).pop(ImportDuplicateNamesChoice.importAsNew),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                    child: Text(
                      'Import as new',
                      style: AppTypography.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  FilledButton(
                    autofocus: true,
                    onPressed: () => Navigator.of(
                      context,
                    ).pop(ImportDuplicateNamesChoice.merge),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                    ),
                    child: Text(
                      'Merge',
                      style: AppTypography.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OptionNote extends StatelessWidget {
  const _OptionNote({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$title: ',
            style: AppTypography.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          TextSpan(
            text: body,
            style: AppTypography.inter(
              fontSize: 13,
              height: 1.4,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
