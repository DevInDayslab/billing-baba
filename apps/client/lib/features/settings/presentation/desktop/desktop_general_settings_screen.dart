import 'dart:async';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/app_lock/presentation/company_passcode_gate.dart';
import 'package:billing_baba/features/business/application/business_profile_sync.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/business/models/business_model.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/edit_business_dialog.dart';
import 'package:billing_baba/core/theme/list_panel_theme.dart';
import 'package:billing_baba/features/backup/application/auto_backup_service.dart';
import 'package:billing_baba/features/settings/application/general_settings_provider.dart';
import 'package:billing_baba/features/settings/application/settings_save_feedback.dart';
import 'package:billing_baba/features/settings/models/desktop_ui_scale.dart';
import 'package:billing_baba/features/settings/models/general_settings.dart';
import 'package:billing_baba/features/settings/models/general_settings_info_catalog.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/general_settings_form_widgets.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_settings_actions.dart';
import 'package:billing_baba/features/app_lock/application/device_passcode_provider.dart';
import 'package:billing_baba/features/app_lock/domain/device_passcode_settings.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/settings_info_dialog.dart';
import 'package:billing_baba/features/settings/presentation/settings_scroll_insets.dart';
import 'package:billing_baba/shared/business/business_currency_options.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Vyapar-style general settings — three columns, no close button.
class DesktopGeneralSettingsScreen extends ConsumerStatefulWidget {
  const DesktopGeneralSettingsScreen({super.key});

  @override
  ConsumerState<DesktopGeneralSettingsScreen> createState() =>
      _DesktopGeneralSettingsScreenState();
}

class _DesktopGeneralSettingsScreenState
    extends ConsumerState<DesktopGeneralSettingsScreen> {
  Future<void> _patch(GeneralSettingsUpdater update) {
    return ref.read(generalSettingsProvider.notifier).patch(update);
  }

  Future<void> _onPasscodeChanged(bool? enabled) async {
    await AppLockSettingsActions.setAppLock(context, ref, enabled == true);
  }

  Future<void> _onChangePasscode() async {
    await AppLockSettingsActions.changePasscode(context, ref);
  }

  Future<void> _onCurrencyChanged(String? code) async {
    if (code == null) return;
    final profile = ref.read(businessProfileProvider).asData?.value;
    if (profile == null || profile.currency == code) return;
    final updated = profile.copyWith(currency: code);
    ref.read(businessProfileProvider.notifier).replaceWith(updated);
    await propagateBusinessProfileListUpdate(ref, updated);
    notifySettingsSaved();
  }

  Future<void> _onDecimalPlacesChanged(int value) async {
    final current = ref
        .read(generalSettingsProvider)
        .requireValue
        .amountDecimalPlaces;
    if (value == current) return;
    await _patch((s) => s.copyWith(amountDecimalPlaces: value));
  }

  Future<void> _selectFirm(BusinessModel business) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final passcode = await confirmCompanyPasscode(
      context,
      businessId: business.id,
      companyName: business.name,
    );
    if (!mounted || passcode == CompanyPasscodeResult.denied) return;
    await _patch((s) => s.copyWith(selectedFirmBusinessId: business.id));
    final currentId = ref.read(currentBusinessProvider)?.id;
    if (currentId != business.id) {
      await openVerifiedCompany(
        container,
        businessId: business.id,
        passcode: passcode,
      );
    }
  }

  Future<void> _commitUiScaleStepIndex(int stepIndex) async {
    final percent = DesktopUiScale.percentForStepIndex(stepIndex);
    await ref
        .read(generalSettingsProvider.notifier)
        .patch(
          (s) => s.copyWith(desktopUiScalePercent: percent),
          silent: true,
        );
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(generalSettingsProvider);
    final profile = ref.watch(businessProfileProvider).asData?.value;
    final businesses = ref.watch(businessListProvider).asData?.value ?? [];
    final autoBackupStatusAsync = ref.watch(autoBackupStatusProvider);
    final passcode =
        ref.watch(devicePasscodeProvider).value ?? DevicePasscodeSettings.off;
    final currencyCode = profile?.currency ?? 'INR';

    return settingsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Text(
          'Could not load settings: $error',
          style: AppTypography.inter(
            fontSize: AppTypography.bodyMediumSize,
            color: AppColors.textSecondary,
          ),
        ),
      ),
      data: (settings) {
        final selectedFirmId = settings.selectedFirmBusinessId.isNotEmpty
            ? settings.selectedFirmBusinessId
            : (ref.read(currentBusinessProvider)?.id ?? '');
        final firms = settings.multiFirmEnabled
            ? businesses
            : businesses.where((b) => b.id == selectedFirmId).toList();
        final displayFirms = firms.isEmpty && selectedFirmId.isNotEmpty
            ? [
                BusinessModel(
                  id: selectedFirmId,
                  name: profile?.name ?? 'Current business',
                  syncStatus: SyncStatus.off,
                  isCurrent: true,
                ),
              ]
            : firms;

        final scalePercent = DesktopUiScale.normalizePercent(
          settings.desktopUiScalePercent,
        );
        final scaleIndex = DesktopUiScale.stepIndexForPercent(scalePercent);
        final autoBackupStatus = autoBackupStatusAsync.asData?.value;

        return ColoredBox(
          color: AppColors.background,
          child: LayoutBuilder(
            builder: (context, constraints) {
              const minColumnWidth = 300.0;
              const columnGap = AppSpacing.md;
              final viewportW = constraints.maxWidth;

              int columnCountFor(double w) {
                if (w >= minColumnWidth * 3 + columnGap * 2) return 3;
                if (w >= minColumnWidth * 2 + columnGap) return 2;
                return 1;
              }

              final columnCount = columnCountFor(viewportW);
              final col1 = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ApplicationColumn(
                    settings: settings,
                    currencyCode: currencyCode,
                    passcode: passcode,
                    onPasscodeChanged: _onPasscodeChanged,
                    onChangePasscode: _onChangePasscode,
                    onCurrencyChanged: _onCurrencyChanged,
                    onDecimalPlaces: _onDecimalPlacesChanged,
                    onPatch: _patch,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _MoreTransactionsColumn(settings: settings, onPatch: _patch),
                ],
              );
              final col2 = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _MultiFirmColumn(
                    settings: settings,
                    firms: displayFirms,
                    selectedFirmId: selectedFirmId,
                    onMultiFirmChanged: (v) => _patch(
                      (s) => s.copyWith(multiFirmEnabled: v ?? false),
                    ),
                    onSelectFirm: _selectFirm,
                    onEditFirm: (id) => showEditBusinessModal(
                      context,
                      businessId: id,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _GodownColumn(
                    settings: settings,
                    onGodownChanged: (v) => ref
                        .read(generalSettingsProvider.notifier)
                        .setGodownStockTransferEnabled(v ?? false),
                  ),
                ],
              );
              final col3 = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _BackupColumn(
                    settings: settings,
                    autoBackupStatus: autoBackupStatus,
                    onPatch: _patch,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _CustomizeColumn(
                    scaleIndex: scaleIndex,
                    scalePercent: scalePercent,
                    onScaleCommit: (index) =>
                        unawaited(_commitUiScaleStepIndex(index)),
                  ),
                ],
              );

              final columns = switch (columnCount) {
                3 => _GeneralSettingsThreeColumnLayout(
                  columnGap: columnGap,
                  col1: col1,
                  col2: col2,
                  col3: col3,
                ),
                2 => _GeneralSettingsTwoColumnLayout(
                  columnGap: columnGap,
                  col1: col1,
                  col2: col2,
                  col3: col3,
                ),
                _ => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    col1,
                    const SizedBox(height: columnGap),
                    col2,
                    const SizedBox(height: columnGap),
                    col3,
                  ],
                ),
              };

              return SingleChildScrollView(
                primary: false,
                padding: SettingsScrollInsets.scrollPadding(
                  context,
                  const EdgeInsets.all(AppSpacing.lg),
                ),
                child: columns,
              );
            },
          ),
        );
      },
    );
  }
}

class _GeneralSettingsThreeColumnLayout extends StatelessWidget {
  const _GeneralSettingsThreeColumnLayout({
    required this.columnGap,
    required this.col1,
    required this.col2,
    required this.col3,
  });

  final double columnGap;
  final Widget col1;
  final Widget col2;
  final Widget col3;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: col1),
        SizedBox(width: columnGap),
        Expanded(child: col2),
        SizedBox(width: columnGap),
        Expanded(child: col3),
      ],
    );
  }
}

class _GeneralSettingsTwoColumnLayout extends StatelessWidget {
  const _GeneralSettingsTwoColumnLayout({
    required this.columnGap,
    required this.col1,
    required this.col2,
    required this.col3,
  });

  final double columnGap;
  final Widget col1;
  final Widget col2;
  final Widget col3;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: col1),
            SizedBox(width: columnGap),
            Expanded(child: col2),
          ],
        ),
        SizedBox(height: columnGap),
        col3,
      ],
    );
  }
}

class _ApplicationColumn extends StatelessWidget {
  const _ApplicationColumn({
    required this.settings,
    required this.currencyCode,
    required this.passcode,
    required this.onPasscodeChanged,
    required this.onChangePasscode,
    required this.onCurrencyChanged,
    required this.onDecimalPlaces,
    required this.onPatch,
  });

  final GeneralSettings settings;
  final String currencyCode;
  final DevicePasscodeSettings passcode;
  final ValueChanged<bool?> onPasscodeChanged;
  final Future<void> Function() onChangePasscode;
  final ValueChanged<String?> onCurrencyChanged;
  final Future<void> Function(int) onDecimalPlaces;
  final Future<void> Function(GeneralSettingsUpdater) onPatch;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GeneralSettingsSectionCard(
          title: 'Application',
          children: [
            GeneralSettingsCheckboxRow(
              label: 'Enable Passcode (this device)',
              value: passcode.appLock,
              onChanged: onPasscodeChanged,
              infoKey: GeneralSettingsInfoKey.enablePasscode,
            ),
            if (passcode.isAnyOn)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => onChangePasscode(),
                  child: const Text('Change PIN'),
                ),
              ),
            GeneralSettingsLabeledField(
              label: 'Business Currency',
              infoKey: GeneralSettingsInfoKey.businessCurrency,
              child: DropdownButtonFormField<String>(
                value: currencyCode,
                isExpanded: true,
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.sm,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    borderSide: const BorderSide(color: listPanelCardBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    borderSide: const BorderSide(color: listPanelCardBorder),
                  ),
                  filled: true,
                  fillColor: AppColors.background,
                ),
                items: [
                  for (final code in BusinessCurrencyOptions.codes)
                    DropdownMenuItem(
                      value: code,
                      child: Text(BusinessCurrencyOptions.labelFor(code)),
                    ),
                ],
                onChanged: onCurrencyChanged,
              ),
            ),
            GeneralSettingsLabeledField(
              label: 'Amount (upto Decimal Places)',
              infoKey: GeneralSettingsInfoKey.amountDecimalPlaces,
              child: GeneralSettingsDecimalField(
                value: settings.amountDecimalPlaces,
                onSubmitted: onDecimalPlaces,
              ),
            ),
            GeneralSettingsCheckboxRow(
              label: 'GSTIN Number',
              value: settings.enableGstinOnParty,
              onChanged: (v) => onPatch(
                (s) => s.copyWith(enableGstinOnParty: v ?? false),
              ),
              infoKey: GeneralSettingsInfoKey.gstinNumber,
            ),
            GeneralSettingsCheckboxRow(
              label: 'Stop Sale on Negative Stock',
              value: settings.stopSaleOnNegativeStock,
              onChanged: (v) => onPatch(
                (s) => s.copyWith(stopSaleOnNegativeStock: v ?? false),
              ),
              infoKey: GeneralSettingsInfoKey.stopSaleOnNegativeStock,
            ),
            GeneralSettingsCheckboxRow(
              label: 'Block New Items from Txn Form',
              value: settings.blockNewItemsFromTxnForm,
              onChanged: (v) => onPatch(
                (s) => s.copyWith(blockNewItemsFromTxnForm: v ?? false),
              ),
              infoKey: GeneralSettingsInfoKey.blockNewItemsFromTxnForm,
            ),
            GeneralSettingsCheckboxRow(
              label: 'Block New Parties from Txn Form',
              value: settings.blockNewPartiesFromTxnForm,
              onChanged: (v) => onPatch(
                (s) => s.copyWith(blockNewPartiesFromTxnForm: v ?? false),
              ),
              infoKey: GeneralSettingsInfoKey.blockNewPartiesFromTxnForm,
            ),
          ],
        ),
      ],
    );
  }
}

class _MoreTransactionsColumn extends StatelessWidget {
  const _MoreTransactionsColumn({
    required this.settings,
    required this.onPatch,
  });

  final GeneralSettings settings;
  final Future<void> Function(GeneralSettingsUpdater) onPatch;

  @override
  Widget build(BuildContext context) {
    return GeneralSettingsSectionCard(
      title: 'More Transactions',
      children: [
        GeneralSettingsCheckboxRow(
          label: 'Estimate/Quotation',
          value: settings.enableEstimateQuotation,
          onChanged: (v) => onPatch(
            (s) => s.copyWith(enableEstimateQuotation: v ?? false),
          ),
          infoKey: GeneralSettingsInfoKey.estimateQuotation,
        ),
        GeneralSettingsCheckboxRow(
          label: 'Proforma Invoice',
          value: settings.enableProformaInvoice,
          onChanged: (v) => onPatch(
            (s) => s.copyWith(enableProformaInvoice: v ?? false),
          ),
          infoKey: GeneralSettingsInfoKey.proformaInvoice,
        ),
        GeneralSettingsCheckboxRow(
          label: 'Sale/Purchase Order',
          value: settings.enableSalePurchaseOrder,
          onChanged: (v) => onPatch(
            (s) => s.copyWith(enableSalePurchaseOrder: v ?? false),
          ),
          infoKey: GeneralSettingsInfoKey.salePurchaseOrder,
        ),
        GeneralSettingsCheckboxRow(
          label: 'Other Income',
          value: settings.enableOtherIncome,
          onChanged: (v) => onPatch(
            (s) => s.copyWith(enableOtherIncome: v ?? false),
          ),
          infoKey: GeneralSettingsInfoKey.otherIncome,
        ),
        GeneralSettingsCheckboxRow(
          label: 'Fixed Assets (FA)',
          value: settings.enableFixedAssets,
          onChanged: (v) => onPatch(
            (s) => s.copyWith(enableFixedAssets: v ?? false),
          ),
          infoKey: GeneralSettingsInfoKey.fixedAssets,
        ),
        GeneralSettingsCheckboxRow(
          label: 'Delivery Challan',
          value: settings.enableDeliveryChallan,
          onChanged: (v) => onPatch(
            (s) => s.copyWith(enableDeliveryChallan: v ?? false),
          ),
          infoKey: GeneralSettingsInfoKey.deliveryChallan,
        ),
        GeneralSettingsCheckboxRow(
          label: 'Goods return on Delivery Challan',
          value:
              settings.enableDeliveryChallan &&
              settings.deliveryChallanGoodsReturn,
          onChanged: settings.enableDeliveryChallan
              ? (v) => onPatch(
                  (s) => s.copyWith(deliveryChallanGoodsReturn: v ?? false),
                )
              : null,
          infoKey: GeneralSettingsInfoKey.deliveryChallanGoodsReturn,
        ),
        GeneralSettingsCheckboxRow(
          label: 'Print amount in Delivery Challan',
          value:
              settings.enableDeliveryChallan &&
              settings.deliveryChallanPrintAmount,
          onChanged: settings.enableDeliveryChallan
              ? (v) => onPatch(
                  (s) => s.copyWith(deliveryChallanPrintAmount: v ?? false),
                )
              : null,
          infoKey: GeneralSettingsInfoKey.deliveryChallanPrintAmount,
        ),
      ],
    );
  }
}

class _MultiFirmColumn extends StatelessWidget {
  const _MultiFirmColumn({
    required this.settings,
    required this.firms,
    required this.selectedFirmId,
    required this.onMultiFirmChanged,
    required this.onSelectFirm,
    required this.onEditFirm,
  });

  final GeneralSettings settings;
  final List<BusinessModel> firms;
  final String selectedFirmId;
  final ValueChanged<bool?> onMultiFirmChanged;
  final Future<void> Function(BusinessModel) onSelectFirm;
  final Future<bool?> Function(String businessId) onEditFirm;

  @override
  Widget build(BuildContext context) {
    return GeneralSettingsSectionCard(
      title: 'Multi Firm',
      children: [
        GeneralSettingsCheckboxRow(
          label: 'Multi Firm',
          value: settings.multiFirmEnabled,
          onChanged: onMultiFirmChanged,
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final firm in firms)
          _FirmSelectRow(
            firm: firm,
            selected: firm.id == selectedFirmId,
            onSelect: () => onSelectFirm(firm),
            onEdit: () => onEditFirm(firm.id),
          ),
      ],
    );
  }
}

class _FirmSelectRow extends StatelessWidget {
  const _FirmSelectRow({
    required this.firm,
    required this.selected,
    required this.onSelect,
    required this.onEdit,
  });

  final BusinessModel firm;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.xs),
      decoration: BoxDecoration(
        borderRadius: AppRadius.smBorder,
        border: Border.all(
          color: selected ? AppColors.primary : listPanelCardBorder,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: onSelect,
        borderRadius: AppRadius.smBorder,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Radio<bool>(
                value: true,
                groupValue: selected,
                onChanged: (_) => onSelect(),
                activeColor: AppColors.primary,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      firm.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.inter(
                        fontWeight: FontWeight.w600,
                        fontSize: AppTypography.bodyMediumSize,
                      ),
                    ),
                    if (firm.isCurrent || firm.syncStatus == SyncStatus.on) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          if (firm.isCurrent)
                            _FirmTag(
                              label: 'DEFAULT',
                              color: AppColors.textSecondary,
                            ),
                          if (firm.syncStatus == SyncStatus.on)
                            _FirmTag(
                              label: 'ALL DEVICES',
                              color: AppColors.primary,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.edit_outlined, size: 18),
                color: AppColors.primary,
                tooltip: 'Edit firm',
                onPressed: onEdit,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(
                  minWidth: 32,
                  minHeight: 32,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FirmTag extends StatelessWidget {
  const _FirmTag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: color.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: AppTypography.inter(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _GodownColumn extends StatelessWidget {
  const _GodownColumn({
    required this.settings,
    required this.onGodownChanged,
  });

  final GeneralSettings settings;
  final ValueChanged<bool?> onGodownChanged;

  @override
  Widget build(BuildContext context) {
    final sections = GeneralSettingsInfoCatalog.sectionsFor(
      GeneralSettingsInfoKey.stockTransferGodowns,
    );
    final description = sections.isNotEmpty ? sections.first.body : '';

    return GeneralSettingsSectionCard(
      title: 'Stock Transfer Between Godowns',
      children: [
        Text(
          description,
          style: AppTypography.inter(
            fontSize: AppTypography.bodySmallSize,
            color: AppColors.textSecondary,
            height: 1.4,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        GeneralSettingsCheckboxRow(
          label: 'Godown management & Stock transfer',
          value: settings.godownStockTransferEnabled,
          onChanged: onGodownChanged,
          infoKey: GeneralSettingsInfoKey.stockTransferGodowns,
        ),
      ],
    );
  }
}

class _BackupColumn extends StatelessWidget {
  const _BackupColumn({
    required this.settings,
    required this.autoBackupStatus,
    required this.onPatch,
  });

  final GeneralSettings settings;
  final AutoBackupStatus? autoBackupStatus;
  final Future<void> Function(GeneralSettingsUpdater) onPatch;

  @override
  Widget build(BuildContext context) {
    final backupLabel = autoBackupStatus?.caption() ?? 'No backup recorded yet';
    final captionColor =
        autoBackupStatus?.lastError != null &&
            autoBackupStatus!.lastError!.trim().isNotEmpty
        ? AppColors.error
        : AppColors.textSecondary;

    return GeneralSettingsSectionCard(
      title: 'Backup & History',
      children: [
        GeneralSettingsCheckboxRow(
          label: 'Auto Backup',
          value: settings.autoBackupEnabled,
          onChanged: (v) => onPatch(
            (s) => s.copyWith(autoBackupEnabled: v ?? false),
          ),
          infoKey: GeneralSettingsInfoKey.autoBackup,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  backupLabel,
                  style: AppTypography.inter(
                    fontSize: AppTypography.bodySmallSize,
                    color: captionColor,
                  ),
                ),
              ),
              SettingsInfoIconButton(
                heading: 'Last Backup',
                infoKey: GeneralSettingsInfoKey.lastBackup,
              ),
            ],
          ),
        ),
        // TODO: Re-enable when audit trail / View History is implemented.
        // GeneralSettingsCheckboxRow(
        //   label: 'Audit Trail',
        //   value: settings.auditTrailEnabled,
        //   onChanged: (v) => onPatch(
        //     (s) => s.copyWith(auditTrailEnabled: v ?? false),
        //   ),
        //   infoKey: GeneralSettingsInfoKey.auditTrail,
        // ),
      ],
    );
  }
}

class _CustomizeColumn extends StatefulWidget {
  const _CustomizeColumn({
    required this.scaleIndex,
    required this.scalePercent,
    required this.onScaleCommit,
  });

  final int scaleIndex;
  final int scalePercent;
  final ValueChanged<int> onScaleCommit;

  @override
  State<_CustomizeColumn> createState() => _CustomizeColumnState();
}

class _CustomizeColumnState extends State<_CustomizeColumn> {
  int? _dragStepIndex;

  int get _activeStepIndex => _dragStepIndex ?? widget.scaleIndex;

  int get _activeScalePercent =>
      DesktopUiScale.percentForStepIndex(_activeStepIndex);

  @override
  void didUpdateWidget(covariant _CustomizeColumn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scaleIndex != widget.scaleIndex) {
      _dragStepIndex = null;
    }
  }

  void _onSliderChanged(double value) {
    final index = value.round().clamp(0, DesktopUiScale.steps.length - 1);
    setState(() => _dragStepIndex = index);
  }

  void _onSliderCommit(double value) {
    final index = value.round().clamp(0, DesktopUiScale.steps.length - 1);
    setState(() => _dragStepIndex = null);
    widget.onScaleCommit(index);
  }

  @override
  Widget build(BuildContext context) {
    final steps = DesktopUiScale.steps;
    final displayPercent = _activeScalePercent;

    return GeneralSettingsSectionCard(
      title: 'Customize Your View',
      children: [
        Text(
          'Choose Your Screen Zoom/Scale',
          style: AppTypography.inter(
            fontWeight: FontWeight.w600,
            fontSize: AppTypography.bodyMediumSize,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'You can use this setting to resize the Billing Baba screen, making it larger or smaller to fit your preferences.',
          style: AppTypography.inter(
            fontSize: AppTypography.bodySmallSize,
            color: AppColors.textSecondary,
            height: 1.4,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Slider(
          value: _activeStepIndex.toDouble(),
          min: 0,
          max: (steps.length - 1).toDouble(),
          divisions: steps.length - 1,
          label: '$displayPercent%',
          onChanged: _onSliderChanged,
          onChangeEnd: _onSliderCommit,
        ),
        Row(
          children: [
            for (var i = 0; i < steps.length; i++)
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: () {
                    setState(() => _dragStepIndex = null);
                    widget.onScaleCommit(i);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${steps[i]}%',
                        textAlign: TextAlign.center,
                        style: AppTypography.inter(
                          fontSize: AppTypography.bodySmallSize,
                          color: steps[i] == displayPercent
                              ? AppColors.primary
                              : AppColors.textSecondary,
                          fontWeight: steps[i] == displayPercent
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Preview the percentage while dragging; the app zoom applies when you release the slider or tap a value.',
          style: AppTypography.inter(
            fontSize: AppTypography.bodySmallSize,
            color: AppColors.textSecondary,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}
