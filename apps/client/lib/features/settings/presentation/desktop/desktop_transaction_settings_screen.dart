import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/core/theme/list_panel_theme.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_settings_actions.dart';
import 'package:billing_baba/features/app_lock/application/device_passcode_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/business/models/business_model.dart';
import 'package:billing_baba/features/sales/application/firm_prefix_settings.dart';
import 'package:billing_baba/features/sales/application/sale_invoice_settings_provider.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_settings.dart';
import 'package:billing_baba/features/sales/presentation/mobile/widgets/sale_invoice_settings_subpages.dart';
import 'package:billing_baba/features/settings/models/transaction_settings_info_catalog.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/general_settings_form_widgets.dart';
import 'package:billing_baba/features/sales/models/transaction_form_extras.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/transaction_firm_dropdown.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/transaction_settings_editors.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/transaction_settings_form_widgets.dart';
import 'package:billing_baba/features/settings/presentation/settings_scroll_insets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef _SaleSettingsUpdater =
    SaleInvoiceSettings Function(SaleInvoiceSettings s);

enum _TransactionSettingsTab {
  document('Document'),
  items('Items'),
  taxTotals('Tax & totals'),
  billing('Billing & POS'),
  more('More');

  const _TransactionSettingsTab(this.label);

  final String label;
}

/// Settings → Transaction (tabbed, same pattern as item settings).
class DesktopTransactionSettingsScreen extends ConsumerStatefulWidget {
  const DesktopTransactionSettingsScreen({
    this.stackSections = false,
    super.key,
  });

  /// Mobile: single scroll column with all tab bodies (no inner tab bar).
  final bool stackSections;

  static InputDecoration dropdownDecoration() {
    return InputDecoration(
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
    );
  }

  static Future<void> openSettingsDialog(BuildContext context, Widget page) {
    return showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(AppSpacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
          child: page,
        ),
      ),
    );
  }

  @override
  ConsumerState<DesktopTransactionSettingsScreen> createState() =>
      _DesktopTransactionSettingsScreenState();
}

class _DesktopTransactionSettingsScreenState
    extends ConsumerState<DesktopTransactionSettingsScreen>
    with SingleTickerProviderStateMixin {
  TabController? _tabController;

  @override
  void initState() {
    super.initState();
    if (!widget.stackSections) {
      _tabController = TabController(
        length: _TransactionSettingsTab.values.length,
        vsync: this,
      );
    }
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(saleInvoiceSettingsProvider);

    return settingsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Text(
          'Could not load transaction settings: $error',
          style: AppTypography.inter(
            fontSize: AppTypography.bodyMediumSize,
            color: AppColors.textSecondary,
          ),
        ),
      ),
      data: (settings) {
        Future<void> patch(_SaleSettingsUpdater update) {
          return ref
              .read(saleInvoiceSettingsProvider.notifier)
              .updateSettings(
                update,
                silent: false,
              );
        }

        final businesses = ref.watch(businessListProvider).asData?.value ?? [];
        final currentId = ref.watch(currentBusinessProvider)?.id ?? '';

        final documentTab = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GeneralSettingsSectionCard(
              title: 'Transaction Header',
              children: [
                TransactionSettingsCheckboxRow(
                  label: 'Invoice/Bill No.',
                  value: settings.invoiceBillNumberEnabled,
                  infoKey: TransactionSettingsInfoKey.invoiceBillNo,
                  onChanged: (v) {
                    final enabled = v ?? false;
                    patch(
                      (s) => s.copyWith(
                        invoiceBillNumberEnabled: enabled,
                        manualInvoiceNumberEnabled: enabled
                            ? s.manualInvoiceNumberEnabled
                            : false,
                      ),
                    );
                  },
                ),
                TransactionSettingsCheckboxRow(
                  label: 'Allow editing sale invoice number',
                  value: settings.manualInvoiceNumberEnabled,
                  infoKey: TransactionSettingsInfoKey.manualInvoiceNumber,
                  onChanged: settings.invoiceBillNumberEnabled
                      ? (v) => patch(
                          (s) => s.copyWith(
                            manualInvoiceNumberEnabled: v ?? false,
                          ),
                        )
                      : null,
                ),
                TransactionSettingsCheckboxRow(
                  label: 'Edit Date and Time',
                  value: settings.editTransactionDateAndTimeEnabled,
                  infoKey:
                      TransactionSettingsInfoKey.editTransactionDateAndTime,
                  onChanged: (v) => patch(
                    (s) => s.copyWith(
                      editTransactionDateAndTimeEnabled: v ?? false,
                    ),
                  ),
                ),
                TransactionSettingsCheckboxRow(
                  label: 'Add Time on Transactions',
                  value: settings.addTimeOnTransactions,
                  infoKey: TransactionSettingsInfoKey.addTimeOnTransactions,
                  onChanged: (v) => patch(
                    (s) => s.copyWith(addTimeOnTransactions: v ?? false),
                  ),
                ),
                TransactionSettingsCheckboxRow(
                  label: 'Print Time on Invoices',
                  value: settings.printTimeOnInvoices,
                  infoKey: TransactionSettingsInfoKey.printTimeOnInvoices,
                  onChanged: (v) => patch(
                    (s) => s.copyWith(printTimeOnInvoices: v ?? false),
                  ),
                ),
                TransactionSettingsCheckboxRow(
                  label: 'Cash Sale by default',
                  value: settings.cashSaleByDefault,
                  infoKey: TransactionSettingsInfoKey.cashSaleByDefault,
                  onChanged: (v) => patch(
                    (s) => s.copyWith(cashSaleByDefault: v ?? false),
                  ),
                ),
                TransactionSettingsCheckboxRow(
                  label: 'Billing Name of Parties',
                  value: settings.billingNameOfParties,
                  infoKey: TransactionSettingsInfoKey.billingNameOfParties,
                  onChanged: (v) => patch(
                    (s) => s.copyWith(billingNameOfParties: v ?? false),
                  ),
                ),
                TransactionSettingsCheckboxRow(
                  label: 'Customers P.O. Details on Transactions',
                  value: settings.poDetailsForCustomer,
                  infoKey: TransactionSettingsInfoKey.customersPoDetails,
                  onChanged: (v) => patch(
                    (s) => s.copyWith(poDetailsForCustomer: v ?? false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            _TransactionPrefixesCard(
              businesses: businesses,
              currentFirmId: currentId,
              currentSettings: settings,
              onUpdateCurrent: patch,
            ),
          ],
        );

        final itemsTab = GeneralSettingsSectionCard(
          title: 'Items Table',
          children: [
            TransactionSettingsCheckboxRow(
              label: 'Inclusive/Exclusive Tax on Rate(Price/Unit)',
              value: settings.allowInclusiveExclusiveTax,
              infoKey: TransactionSettingsInfoKey.inclusiveExclusiveTax,
              onChanged: (v) => patch(
                (s) => s.copyWith(allowInclusiveExclusiveTax: v ?? false),
              ),
            ),
            TransactionSettingsCheckboxRow(
              label: 'Display Purchase Price of Items',
              value: settings.displayPurchasePrice,
              infoKey: TransactionSettingsInfoKey.displayPurchasePrice,
              onChanged: (v) => patch(
                (s) => s.copyWith(displayPurchasePrice: v ?? false),
              ),
            ),
            TransactionSettingsCheckboxRow(
              label: 'Show last 5 Sale Price of Items',
              value: settings.showLast5SalePrice,
              infoKey: TransactionSettingsInfoKey.showLast5SalePrice,
              onChanged: (v) => patch(
                (s) => s.copyWith(showLast5SalePrice: v ?? false),
              ),
            ),
            TransactionSettingsCheckboxRow(
              label: 'Show last 5 Purchase Price of Items',
              value: settings.showLast5PurchasePrice,
              infoKey: TransactionSettingsInfoKey.showLast5PurchasePrice,
              onChanged: (v) => patch(
                (s) => s.copyWith(showLast5PurchasePrice: v ?? false),
              ),
            ),
            TransactionSettingsCheckboxRow(
              label: 'Free Item Quantity',
              value: settings.freeItemQuantity,
              infoKey: TransactionSettingsInfoKey.freeItemQuantity,
              onChanged: (v) => patch(
                (s) => s.copyWith(freeItemQuantity: v ?? false),
              ),
            ),
            TransactionSettingsCheckboxRow(
              label: settings.countColumnLabel,
              value: settings.countColumnEnabled,
              infoKey: TransactionSettingsInfoKey.count,
              onChanged: (v) => patch(
                (s) => s.copyWith(countColumnEnabled: v ?? false),
              ),
            ),
          ],
        );

        final taxTotalsTab = GeneralSettingsSectionCard(
          title: 'Taxes, Discount & Totals',
          children: [
            TransactionSettingsCheckboxRow(
              label: 'Transaction wise Tax',
              value: settings.transactionWiseTax,
              infoKey: TransactionSettingsInfoKey.transactionWiseTax,
              onChanged: (v) => patch(
                (s) => s.copyWith(transactionWiseTax: v ?? false),
              ),
            ),
            TransactionSettingsCheckboxRow(
              label: 'Transaction wise Discount',
              value: settings.transactionWiseDiscount,
              infoKey: TransactionSettingsInfoKey.transactionWiseDiscount,
              onChanged: (v) => patch(
                (s) => s.copyWith(transactionWiseDiscount: v ?? false),
              ),
            ),
            TransactionSettingsCheckboxRow(
              label: 'Round Off Total',
              value: settings.roundOffTransactionAmount,
              infoKey: TransactionSettingsInfoKey.roundOffTotal,
              onChanged: (v) => patch(
                (s) => s.copyWith(roundOffTransactionAmount: v ?? false),
              ),
            ),
            if (settings.roundOffTransactionAmount)
              Padding(
                padding: const EdgeInsets.only(left: AppSpacing.xl),
                child: _RoundOffControls(
                  roundOffMode: settings.formExtras.roundOffMode,
                  roundOffToValue: settings.roundOffToValue,
                  onModeChanged: (mode) => patch(
                    (s) => s.copyWith(
                      formExtras: s.formExtras.copyWith(roundOffMode: mode),
                    ),
                  ),
                  onTargetChanged: (v) =>
                      patch((s) => s.copyWith(roundOffToValue: v)),
                ),
              ),
          ],
        );

        final billingTab = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GeneralSettingsSectionCard(
              title: 'Create new sale documents using',
              children: [
                RadioListTile<SaleTransactionCreateUi>(
                  title: Text(SaleTransactionCreateUi.classicForm.label),
                  subtitle: const Text(
                    'Full-page sale, estimate, proforma, and related forms',
                  ),
                  value: SaleTransactionCreateUi.classicForm,
                  groupValue: settings.transactionCreateUi,
                  activeColor: AppColors.primary,
                  onChanged: (v) {
                    if (v == null) return;
                    patch((s) => s.copyWith(transactionCreateUi: v));
                  },
                ),
                RadioListTile<SaleTransactionCreateUi>(
                  title: Text(SaleTransactionCreateUi.saleScreen.label),
                  subtitle: const Text(
                    'Desktop counter with catalog and cart (Add opens sale screen)',
                  ),
                  value: SaleTransactionCreateUi.saleScreen,
                  groupValue: settings.transactionCreateUi,
                  activeColor: AppColors.primary,
                  onChanged: (v) {
                    if (v == null) return;
                    patch((s) => s.copyWith(transactionCreateUi: v));
                  },
                ),
              ],
            ),
            if (settings.transactionCreateUi.usesBillingType) ...[
              const SizedBox(height: AppSpacing.md),
              GeneralSettingsSectionCard(
                title: 'Billing Type',
                children: [
                  RadioListTile<SaleBillingFormMode>(
                    title: const Text('Lite Sale'),
                    value: SaleBillingFormMode.liteSale,
                    groupValue: settings.billingFormMode,
                    activeColor: AppColors.primary,
                    onChanged: (v) {
                      if (v == null) return;
                      patch((s) => s.copyWith(billingFormMode: v));
                    },
                  ),
                  RadioListTile<SaleBillingFormMode>(
                    title: const Text('Full Sale'),
                    value: SaleBillingFormMode.fullSale,
                    groupValue: settings.billingFormMode,
                    activeColor: AppColors.primary,
                    onChanged: (v) {
                      if (v == null) return;
                      patch((s) => s.copyWith(billingFormMode: v));
                    },
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            GeneralSettingsSectionCard(
              title: 'After completing a POS sale',
              children: [
                for (final action in PosAfterSaleAction.values)
                  RadioListTile<PosAfterSaleAction>(
                    title: Text(action.label),
                    subtitle: Text(action.description),
                    value: action,
                    groupValue: settings.posAfterSaleAction,
                    activeColor: AppColors.primary,
                    onChanged: (v) {
                      if (v == null) return;
                      patch((s) => s.copyWith(posAfterSaleAction: v));
                    },
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            GeneralSettingsSectionCard(
              title: 'POS / sale screen window',
              children: [
                RadioListTile<SaleScreenWindowMode>(
                  title: Text(SaleScreenWindowMode.workArea.label),
                  subtitle: const Text(
                    'Opens maximized above the taskbar so you can switch apps',
                  ),
                  value: SaleScreenWindowMode.workArea,
                  groupValue: settings.saleScreenWindowMode,
                  activeColor: AppColors.primary,
                  onChanged: (v) {
                    if (v == null) return;
                    patch((s) => s.copyWith(saleScreenWindowMode: v));
                  },
                ),
                RadioListTile<SaleScreenWindowMode>(
                  title: Text(SaleScreenWindowMode.fullScreen.label),
                  subtitle: const Text(
                    'Covers the whole display, including the taskbar',
                  ),
                  value: SaleScreenWindowMode.fullScreen,
                  groupValue: settings.saleScreenWindowMode,
                  activeColor: AppColors.primary,
                  onChanged: (v) {
                    if (v == null) return;
                    patch((s) => s.copyWith(saleScreenWindowMode: v));
                  },
                ),
              ],
            ),
          ],
        );

        final moreTab = GeneralSettingsSectionCard(
          title: 'More Transaction Features',
          children: [
            // TODO: Re-enable when e-way bill integration is ready.
            // TransactionSettingsCheckboxRow(
            //   label: 'E-way bill no',
            //   value: settings.eWayBillNumberEnabled,
            //   infoKey: TransactionSettingsInfoKey.eWayBillNo,
            //   onChanged: (v) => patch(
            //     (s) => s.copyWith(eWayBillNumberEnabled: v ?? false),
            //   ),
            // ),
            TransactionSettingsCheckboxRow(
              label: 'Quick Entry',
              value: settings.quickEntry,
              infoKey: TransactionSettingsInfoKey.quickEntry,
              onChanged: (v) => patch(
                (s) => s.copyWith(quickEntry: v ?? false),
              ),
            ),
            // TODO: Re-enable when invoice preview setting is finalized.
            // TransactionSettingsCheckboxRow(
            //   label: 'Do not Show Invoice Preview',
            //   value: !settings.enableInvoicePreview,
            //   infoKey: TransactionSettingsInfoKey.doNotShowInvoicePreview,
            //   onChanged: (v) => patch(
            //     (s) => s.copyWith(enableInvoicePreview: !(v ?? false)),
            //   ),
            // ),
            TransactionSettingsCheckboxRow(
              label: 'Repeat Invoices',
              value: settings.repeatInvoices,
              infoKey: TransactionSettingsInfoKey.repeatInvoices,
              onChanged: (v) => patch(
                (s) => s.copyWith(repeatInvoices: v ?? false),
              ),
            ),
            TransactionSettingsCheckboxRow(
              label:
                  'Enable Passcode for transaction edit/delete (this device)',
              value:
                  ref.watch(devicePasscodeProvider).value?.editDelete ?? false,
              infoKey: TransactionSettingsInfoKey.passcodeEditDelete,
              onChanged: (v) => unawaited(
                AppLockSettingsActions.setEditDelete(context, ref, v ?? false),
              ),
            ),
            TransactionSettingsCheckboxRow(
              label: 'Discount During Payments',
              value: settings.discountDuringPayment,
              infoKey: TransactionSettingsInfoKey.discountDuringPayments,
              onChanged: (v) => patch(
                (s) => s.copyWith(discountDuringPayment: v ?? false),
              ),
            ),
            TransactionSettingsCheckboxRow(
              label: 'Link Payments to Invoices',
              value: settings.linkPaymentsToInvoices,
              infoKey: TransactionSettingsInfoKey.linkPaymentsToInvoices,
              onChanged: (v) => patch(
                (s) => s.copyWith(linkPaymentsToInvoices: v ?? false),
              ),
            ),
            TransactionSettingsCheckboxRow(
              label: 'Due Dates and Payment Terms',
              value: settings.dueDatesAndPaymentTerms,
              infoKey: TransactionSettingsInfoKey.dueDatesPaymentTerms,
              linkLabel: 'Set Payment Terms',
              onLinkTap: () => showPaymentTermsEditor(
                context: context,
                initial: settings.formExtras.paymentTerms,
                onSave: (terms) => patch(
                  (s) => s.copyWith(
                    formExtras: s.formExtras.copyWith(paymentTerms: terms),
                  ),
                ),
              ),
              onChanged: (v) => patch(
                (s) => s.copyWith(dueDatesAndPaymentTerms: v ?? false),
              ),
            ),
            TransactionSettingsCheckboxRow(
              label: 'Show Profit while making Sale Invoice',
              value: settings.showProfitOnSaleInvoice,
              infoKey: TransactionSettingsInfoKey.showProfitOnSaleInvoice,
              onChanged: (v) => patch(
                (s) => s.copyWith(showProfitOnSaleInvoice: v ?? false),
              ),
            ),
            TransactionSettingsCheckboxRow(
              label: "Show 'Wholesale Price' toggle on Invoice",
              value: settings.wholesalePriceToggleOnInvoice,
              infoKey: TransactionSettingsInfoKey.wholesalePriceToggle,
              onChanged: (v) => patch(
                (s) => s.copyWith(wholesalePriceToggleOnInvoice: v ?? false),
              ),
            ),
            TransactionSettingsCheckboxRow(
              label: 'Terms and Conditions',
              value: settings.termsAndConditionsEnabled,
              infoKey: TransactionSettingsInfoKey.termsAndConditions,
              linkLabel: 'Set Terms and Conditions',
              showLink: settings.termsAndConditionsEnabled,
              onLinkTap: () =>
                  DesktopTransactionSettingsScreen.openSettingsDialog(
                    context,
                    const SaleInvoiceTermsSettingsPage(),
                  ),
              onChanged: (v) => patch(
                (s) => s.copyWith(termsAndConditionsEnabled: v ?? false),
              ),
            ),
            // TODO: Re-enable when additional fields editor is ready.
            // TransactionSettingsLinkButton(
            //   label: 'Additional Fields >',
            //   onTap: () => DesktopTransactionSettingsScreen.openSettingsDialog(
            //     context,
            //     const SaleInvoiceAdditionalFieldsPage(),
            //   ),
            // ),
            TransactionSettingsLinkButton(
              label: 'Transportation Details >',
              onTap: () => showTransportationEditor(
                context: context,
                initial: settings.formExtras.transportFields,
                onSave: (fields) => patch(
                  (s) => s.copyWith(
                    formExtras: s.formExtras.copyWith(
                      transportFields: fields,
                    ),
                  ),
                ),
              ),
            ),
            TransactionSettingsLinkButton(
              label: 'Additional Charges >',
              onTap: () => showAdditionalChargesEditor(
                context: context,
                ref: ref,
                enabled: settings.additionalChargesEnabled,
                charges: settings.formExtras.additionalCharges,
                onSave: (enabled, charges) => patch(
                  (s) => s.copyWith(
                    additionalChargesEnabled: enabled,
                    formExtras: s.formExtras.copyWith(
                      additionalCharges: charges,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );

        if (widget.stackSections) {
          return ColoredBox(
            color: AppColors.background,
            child: SingleChildScrollView(
              primary: true,
              padding: SettingsScrollInsets.scrollPadding(
                context,
                const EdgeInsets.all(AppSpacing.lg),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  documentTab,
                  const SizedBox(height: AppSpacing.lg),
                  itemsTab,
                  const SizedBox(height: AppSpacing.lg),
                  taxTotalsTab,
                  const SizedBox(height: AppSpacing.lg),
                  billingTab,
                  const SizedBox(height: AppSpacing.lg),
                  moreTab,
                ],
              ),
            ),
          );
        }

        final tabController = _tabController!;
        return ColoredBox(
          color: AppColors.background,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Material(
                color: AppColors.surface,
                child: TabBar(
                  controller: tabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelColor: AppColors.primary,
                  unselectedLabelColor: AppColors.textSecondary,
                  indicatorColor: AppColors.primary,
                  indicatorWeight: 3,
                  dividerColor: listPanelCardBorder,
                  labelStyle: AppTypography.inter(
                    fontSize: AppTypography.bodyMediumSize,
                    fontWeight: FontWeight.w600,
                  ),
                  unselectedLabelStyle: AppTypography.inter(
                    fontSize: AppTypography.bodyMediumSize,
                    fontWeight: FontWeight.w500,
                  ),
                  tabs: [
                    for (final tab in _TransactionSettingsTab.values)
                      Tab(text: tab.label),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  controller: tabController,
                  children: [
                    _TransactionSettingsTabPane(
                      scrollable: true,
                      child: documentTab,
                    ),
                    _TransactionSettingsTabPane(child: itemsTab),
                    _TransactionSettingsTabPane(child: taxTotalsTab),
                    _TransactionSettingsTabPane(
                      scrollable: true,
                      child: billingTab,
                    ),
                    _TransactionSettingsTabPane(
                      scrollable: true,
                      child: moreTab,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TransactionSettingsTabPane extends StatelessWidget {
  const _TransactionSettingsTabPane({
    required this.child,
    this.scrollable = false,
  });

  final Widget child;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final padded = Padding(
      padding: SettingsScrollInsets.scrollPadding(
        context,
        const EdgeInsets.all(AppSpacing.lg),
      ),
      child: child,
    );
    if (!scrollable) return padded;
    return SingleChildScrollView(primary: false, child: padded);
  }
}

class _RoundOffControls extends StatelessWidget {
  const _RoundOffControls({
    required this.roundOffMode,
    required this.roundOffToValue,
    required this.onModeChanged,
    required this.onTargetChanged,
  });

  final RoundOffMode roundOffMode;
  final int roundOffToValue;
  final ValueChanged<RoundOffMode> onModeChanged;
  final ValueChanged<int> onTargetChanged;

  @override
  Widget build(BuildContext context) {
    final targetValue = roundOffTargetValues.contains(roundOffToValue)
        ? roundOffToValue
        : roundOffTargetValues.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<RoundOffMode>(
          value: roundOffMode,
          isExpanded: true,
          decoration: DesktopTransactionSettingsScreen.dropdownDecoration(),
          items: [
            for (final mode in RoundOffMode.valuesInOrder)
              DropdownMenuItem(value: mode, child: Text(mode.label)),
          ],
          onChanged: (mode) {
            if (mode == null) return;
            onModeChanged(mode);
          },
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Text(
              'To',
              style: AppTypography.inter(
                fontSize: AppTypography.bodySmallSize,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: DropdownButtonFormField<int>(
                value: targetValue,
                isExpanded: true,
                decoration:
                    DesktopTransactionSettingsScreen.dropdownDecoration(),
                items: [
                  for (final n in roundOffTargetValues)
                    DropdownMenuItem(value: n, child: Text('$n')),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  onTargetChanged(v);
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TransactionPrefixesCard extends StatelessWidget {
  const _TransactionPrefixesCard({
    required this.businesses,
    required this.currentFirmId,
    required this.currentSettings,
    required this.onUpdateCurrent,
  });

  final List<BusinessModel> businesses;
  final String currentFirmId;
  final SaleInvoiceSettings currentSettings;
  final Future<void> Function(SaleInvoiceSettingsUpdater updater)
  onUpdateCurrent;

  @override
  Widget build(BuildContext context) {
    return FirmPrefixScope(
      currentFirmId: currentFirmId,
      currentSettings: currentSettings,
      onUpdateCurrent: onUpdateCurrent,
      builder: _card,
    );
  }

  Widget _card(BuildContext context, FirmPrefixSelection selection) {
    final matches = businesses.where((b) => b.id == selection.firmId);
    final firmName = matches.isEmpty ? 'Current firm' : matches.first.name;
    final settings = selection.settings;

    return GeneralSettingsSectionCard(
      title: 'Transaction Prefixes',
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Row(
            children: [
              Text(
                'Firm',
                style: AppTypography.inter(
                  fontSize: AppTypography.bodySmallSize,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: TransactionFirmDropdown(
                  businesses: businesses,
                  selectedFirmId: selection.firmId,
                  fallbackName: firmName,
                  decoration:
                      DesktopTransactionSettingsScreen.dropdownDecoration(),
                  onSelected: selection.select,
                ),
              ),
            ],
          ),
        ),
        if (settings == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: selection.isLoading
                ? const LinearProgressIndicator()
                : Text(
                    'Open $firmName once on this device to edit its prefixes.',
                    style: AppTypography.inter(
                      fontSize: AppTypography.bodySmallSize,
                      color: AppColors.textSecondary,
                    ),
                  ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final columnWidth = (constraints.maxWidth - AppSpacing.sm) / 2;
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final type in transactionSettingsPrefixTypes)
                    SizedBox(
                      key: ValueKey('${selection.firmId}_${type.name}'),
                      width: columnWidth,
                      child: TransactionPrefixField(
                        type: type,
                        selected: settings.prefixFor(type),
                        firmName: firmName,
                        customPrefixes: settings.formExtras.customPrefixes,
                        onSelected: (value) => unawaited(
                          selection.update(
                            (s) => s.copyWith(
                              transactionPrefixes: {
                                ...s.transactionPrefixes,
                                type: value,
                              },
                            ),
                          ),
                        ),
                        onAddCustom: (value) => unawaited(
                          selection.update(
                            (s) => s.copyWith(
                              formExtras: s.formExtras.copyWith(
                                customPrefixes: [
                                  ...s.formExtras.customPrefixes,
                                  if (!s.formExtras.customPrefixes.contains(
                                    value,
                                  ))
                                    value,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}
