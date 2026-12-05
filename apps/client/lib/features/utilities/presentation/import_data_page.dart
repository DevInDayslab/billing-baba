import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_business_data_content.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_from_vyapar_shell.dart'
    show ImportBackupSource;
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_method_card.dart';
import 'package:flutter/material.dart';

/// One place to move from other billing software: pick the app, pick its
/// file, tick what to bring.
class ImportDataPage extends StatefulWidget {
  const ImportDataPage({super.key});

  @override
  State<ImportDataPage> createState() => _ImportDataPageState();
}

class _ImportDataPageState extends State<ImportDataPage> {
  ImportBackupSource? _source;

  static const List<(ImportBackupSource, IconData, String)> _sources = [
    (
      ImportBackupSource.vyapar,
      Icons.drive_folder_upload_outlined,
      'Parties, items, sales, purchases, returns and payments, from a '
          'Vyapar backup.',
    ),
    (
      ImportBackupSource.tally,
      Icons.account_balance_outlined,
      'Customers and suppliers with opening balances, from a Tally ledger '
          'list.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final source = _source;
    if (source != null) {
      return ImportBusinessDataContent(
        source: source,
        onBack: () => setState(() => _source = null),
      );
    }
    return ColoredBox(
      color: AppColors.background,
      child: Align(
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Import From Other Software',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                const Text(
                  'Which app are you moving from?',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: AppSpacing.lg),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, (src, icon, text))
                          in _sources.indexed) ...[
                        if (i > 0) const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: ImportMethodCard(
                            isSelected: false,
                            icon: icon,
                            title: src.name,
                            description: text,
                            onTap: () => setState(() => _source = src),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
