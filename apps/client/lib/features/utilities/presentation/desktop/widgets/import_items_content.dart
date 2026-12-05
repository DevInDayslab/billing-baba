import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:billing_baba/features/utilities/application/import_items_excel_provider.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_items_excel_content.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_items_from_business_content.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_items_library_content.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_method_card.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_business_data_content.dart';
import 'package:billing_baba/features/utilities/presentation/desktop/widgets/import_from_vyapar_shell.dart'
    show ImportBackupSource;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

const _cardBorder = Color(0xFFE0E0E0);

enum ImportItemsMethod { barcode, library, excel, business, vyapar }

class ImportItemsContent extends ConsumerStatefulWidget {
  const ImportItemsContent({super.key});

  @override
  ConsumerState<ImportItemsContent> createState() => _ImportItemsContentState();
}

class _ImportItemsContentState extends ConsumerState<ImportItemsContent> {
  ImportItemsMethod _selectedMethod = ImportItemsMethod.barcode;
  bool _showExcelFlow = false;
  bool _showLibraryFlow = false;
  bool _showBusinessFlow = false;
  bool _showVyaparFlow = false;

  @override
  Widget build(BuildContext context) {
    if (_showBusinessFlow) {
      return ImportItemsFromBusinessContent(
        onBack: () => setState(() => _showBusinessFlow = false),
      );
    }

    if (_showVyaparFlow) {
      return ImportBusinessDataContent(
        source: ImportBackupSource.vyapar,
        onBack: () => setState(() => _showVyaparFlow = false),
      );
    }

    if (_showExcelFlow) {
      return ImportItemsExcelContent(
        onBack: () => setState(() => _showExcelFlow = false),
      );
    }

    if (_showLibraryFlow) {
      return ImportItemsLibraryContent(
        onBack: () => setState(() => _showLibraryFlow = false),
      );
    }

    return ColoredBox(
      color: AppColors.background,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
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
                      'Import Items',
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
                                      ImportItemsMethod.barcode,
                                  showRecommended: true,
                                  icon: Icons.qr_code_scanner_outlined,
                                  title: 'Import From Barcode',
                                  description:
                                      'Import item details by scanning barcodes. '
                                      'Billing Baba uses a library of 100 Mn+ '
                                      'standard barcodes to fetch all details of '
                                      'your items in seconds.',
                                  onTap: () => setState(
                                    () => _selectedMethod =
                                        ImportItemsMethod.barcode,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: ImportMethodCard(
                                  isSelected:
                                      _selectedMethod ==
                                      ImportItemsMethod.library,
                                  icon: Icons.local_library_outlined,
                                  title: 'Import From Billing Baba Library',
                                  description:
                                      'Browse the Billing Baba master catalogue '
                                      'by industry, category and brand, and add '
                                      'ready-made items with prices to your '
                                      'inventory in one click.',
                                  onTap: () => setState(
                                    () => _selectedMethod =
                                        ImportItemsMethod.library,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: ImportMethodCard(
                                  isSelected:
                                      _selectedMethod ==
                                      ImportItemsMethod.excel,
                                  icon: Icons.table_chart_outlined,
                                  title: 'Import From Excel',
                                  description:
                                      'Import item data from excel files in your system',
                                  onTap: () => setState(
                                    () => _selectedMethod =
                                        ImportItemsMethod.excel,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: ImportMethodCard(
                                  isSelected:
                                      _selectedMethod ==
                                      ImportItemsMethod.business,
                                  icon: Icons.storefront_outlined,
                                  title: 'Import From Another Business',
                                  description:
                                      'Copy items from one of your other '
                                      'businesses. Locked businesses ask for '
                                      'their passcode first.',
                                  onTap: () => setState(
                                    () => _selectedMethod =
                                        ImportItemsMethod.business,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: ImportMethodCard(
                                  isSelected:
                                      _selectedMethod ==
                                      ImportItemsMethod.vyapar,
                                  icon: Icons.drive_folder_upload_outlined,
                                  title: 'Import From Vyapar',
                                  description:
                                      'Bring parties, items, bills and '
                                      'payments from a Vyapar backup in one go.',
                                  onTap: () => setState(
                                    () => _selectedMethod =
                                        ImportItemsMethod.vyapar,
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

  void _onContinue() {
    switch (_selectedMethod) {
      case ImportItemsMethod.barcode:
        context.push(AppRoutes.utilitiesAddItemsBarcode);
      case ImportItemsMethod.library:
        setState(() => _showLibraryFlow = true);
      case ImportItemsMethod.excel:
        ref.read(importItemsExcelProvider.notifier).reset();
        setState(() => _showExcelFlow = true);
      case ImportItemsMethod.business:
        setState(() => _showBusinessFlow = true);
      case ImportItemsMethod.vyapar:
        setState(() => _showVyaparFlow = true);
    }
  }
}
