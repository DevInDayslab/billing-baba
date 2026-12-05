import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:billing_baba/features/utilities/application/import_parties_excel_provider.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_from_vyapar_shell.dart'
    show ImportBackupSource;
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_business_data_content.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_method_card.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_parties_excel_content.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_parties_from_business_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _cardBorder = Color(0xFFE0E0E0);

enum ImportPartiesMethod { excel, business, vyapar, tally }

/// Desktop Import Parties entry: choose Excel or another business.
class ImportPartiesContent extends ConsumerStatefulWidget {
  const ImportPartiesContent({super.key});

  @override
  ConsumerState<ImportPartiesContent> createState() =>
      _ImportPartiesContentState();
}

class _ImportPartiesContentState extends ConsumerState<ImportPartiesContent> {
  ImportPartiesMethod _selectedMethod = ImportPartiesMethod.excel;
  ImportPartiesMethod? _activeFlow;

  @override
  Widget build(BuildContext context) {
    switch (_activeFlow) {
      case ImportPartiesMethod.excel:
        return ImportPartiesExcelContent(onBack: _backToPicker);
      case ImportPartiesMethod.business:
        return ImportPartiesFromBusinessContent(onBack: _backToPicker);
      case ImportPartiesMethod.vyapar:
        return ImportBusinessDataContent(
          source: ImportBackupSource.vyapar,
          onBack: _backToPicker,
        );
      case ImportPartiesMethod.tally:
        return ImportBusinessDataContent(
          source: ImportBackupSource.tally,
          onBack: _backToPicker,
        );
      case null:
        break;
    }

    return ColoredBox(
      color: AppColors.background,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppRadius.lgBorder,
                border: Border.all(color: _cardBorder),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 16,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.lg,
                      AppSpacing.lg,
                      AppSpacing.md,
                    ),
                    child: Text(
                      'Import Parties',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const Divider(height: 1, color: _cardBorder),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.xl,
                      AppSpacing.lg,
                      AppSpacing.lg,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Select Import Method',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xl),
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: ImportMethodCard(
                                  isSelected:
                                      _selectedMethod ==
                                      ImportPartiesMethod.excel,
                                  icon: Icons.table_chart_outlined,
                                  title: 'Import From Excel',
                                  description:
                                      'Import party data from excel files in your system',
                                  onTap: () => setState(
                                    () => _selectedMethod =
                                        ImportPartiesMethod.excel,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: ImportMethodCard(
                                  isSelected:
                                      _selectedMethod ==
                                      ImportPartiesMethod.business,
                                  icon: Icons.storefront_outlined,
                                  title: 'Import From Another Business',
                                  description:
                                      'Copy parties from one of your other '
                                      'businesses. Locked businesses ask for '
                                      'their passcode first.',
                                  onTap: () => setState(
                                    () => _selectedMethod =
                                        ImportPartiesMethod.business,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: ImportMethodCard(
                                  isSelected:
                                      _selectedMethod ==
                                      ImportPartiesMethod.vyapar,
                                  icon: Icons.drive_folder_upload_outlined,
                                  title: 'Import From Vyapar',
                                  description:
                                      'Bring parties, items, bills and '
                                      'payments from a Vyapar backup in one go.',
                                  onTap: () => setState(
                                    () => _selectedMethod =
                                        ImportPartiesMethod.vyapar,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: ImportMethodCard(
                                  isSelected:
                                      _selectedMethod ==
                                      ImportPartiesMethod.tally,
                                  icon: Icons.account_balance_outlined,
                                  title: 'Import From Tally',
                                  description:
                                      'Bring your Sundry Debtors and '
                                      'Creditors, with their opening '
                                      'balances, from a Tally ledger list.',
                                  onTap: () => setState(
                                    () => _selectedMethod =
                                        ImportPartiesMethod.tally,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: _cardBorder),
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton(
                        onPressed: _onContinue,
                        style: FilledButton.styleFrom(
                          backgroundColor: inventoryPrimaryOrange,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 36,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                        child: const Text(
                          'Continue',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _backToPicker() => setState(() => _activeFlow = null);

  void _onContinue() {
    if (_selectedMethod == ImportPartiesMethod.excel) {
      ref.read(importPartiesExcelProvider.notifier).reset();
    }
    setState(() => _activeFlow = _selectedMethod);
  }
}
