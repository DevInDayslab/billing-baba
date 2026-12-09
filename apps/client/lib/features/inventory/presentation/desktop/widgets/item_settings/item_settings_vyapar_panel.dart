import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/core/theme/list_panel_theme.dart';
import 'package:billing_baba/features/inventory/application/inventory_units_provider.dart';
import 'package:billing_baba/features/inventory/application/item_settings_provider.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/inventory/models/item_settings_info_catalog.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_settings/expiry_tracking_settings_rows.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_settings/item_settings_additional_fields_section.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_settings/item_settings_custom_fields_dialog.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_settings/item_settings_desktop_dialogs.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_settings/item_settings_vyapar_form_widgets.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/select_unit_dialog.dart';
import 'package:billing_baba/features/inventory/presentation/item_type_scope_change.dart';
import 'package:billing_baba/features/inventory/utils/item_quantity_input.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/general_settings_form_widgets.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/settings_info_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum _ItemSettingsVyaparTab {
  general('General'),
  inventory('Inventory'),
  units('Units'),
  pricing('Pricing'),
  fields('Fields');

  const _ItemSettingsVyaparTab(this.label);

  final String label;
}

class ItemSettingsVyaparPanel extends ConsumerStatefulWidget {
  const ItemSettingsVyaparPanel({super.key});

  @override
  ConsumerState<ItemSettingsVyaparPanel> createState() =>
      _ItemSettingsVyaparPanelState();
}

class _ItemSettingsVyaparPanelState
    extends ConsumerState<ItemSettingsVyaparPanel>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: _ItemSettingsVyaparTab.values.length,
      vsync: this,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(itemSettingsProvider);
    return settingsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Could not load item settings: $e')),
      data: (settings) {
        Future<void> patch(ItemSettingsUpdater update) {
          return ref.read(itemSettingsProvider.notifier).patch(update);
        }

        final units =
            ref.watch(inventoryUnitsProvider).value ?? const <InventoryUnit>[];

        return ColoredBox(
          color: AppColors.background,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Material(
                color: AppColors.surface,
                child: TabBar(
                  controller: _tabController,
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
                    for (final tab in _ItemSettingsVyaparTab.values)
                      Tab(text: tab.label),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _ItemSettingsTabPane(
                      child: _ItemSettingsGeneralTab(
                        settings: settings,
                        onPatch: patch,
                      ),
                    ),
                    _ItemSettingsTabPane(
                      child: _ItemSettingsInventoryTab(
                        settings: settings,
                        onPatch: patch,
                      ),
                    ),
                    _ItemSettingsTabPane(
                      child: _ItemSettingsUnitsTab(
                        settings: settings,
                        onPatch: patch,
                        units: units,
                      ),
                    ),
                    _ItemSettingsTabPane(
                      child: _ItemSettingsPricingTab(
                        settings: settings,
                        onPatch: patch,
                      ),
                    ),
                    _ItemSettingsTabPane(
                      scrollable: true,
                      child: _ItemSettingsFieldsTab(
                        settings: settings,
                        onPatch: patch,
                      ),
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

class _ItemSettingsTabPane extends StatelessWidget {
  const _ItemSettingsTabPane({
    required this.child,
    this.scrollable = false,
  });

  final Widget child;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final padded = Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: child,
    );
    if (!scrollable) return padded;
    return SingleChildScrollView(child: padded);
  }
}

class _ItemSettingsGeneralTab extends ConsumerStatefulWidget {
  const _ItemSettingsGeneralTab({
    required this.settings,
    required this.onPatch,
  });

  final ItemSettings settings;
  final Future<void> Function(ItemSettingsUpdater) onPatch;

  @override
  ConsumerState<_ItemSettingsGeneralTab> createState() =>
      _ItemSettingsGeneralTabState();
}

class _ItemSettingsGeneralTabState
    extends ConsumerState<_ItemSettingsGeneralTab> {
  /// Bumped when a scope change is cancelled so the dropdown snaps back.
  int _scopeResetNonce = 0;

  ItemSettings get settings => widget.settings;
  Future<void> Function(ItemSettingsUpdater) get onPatch => widget.onPatch;

  Future<void> _onScopeChanged(String label) async {
    final next = ItemTypeScopeX.fromVyaparLabel(label);
    final ok = await confirmItemTypeScopeChange(
      context: context,
      ref: ref,
      from: settings.itemTypeScope,
      to: next,
    );
    if (!mounted) return;
    if (!ok) {
      setState(() => _scopeResetNonce++);
      return;
    }
    await onPatch((s) => s.copyWith(itemTypeScope: next));
  }

  @override
  Widget build(BuildContext context) {
    final v = settings.vyapar;
    return GeneralSettingsSectionCard(
      title: 'General',
      children: [
        ItemSettingsVyaparCheckboxRow(
          label: 'Enable Item',
          value: settings.enableItem,
          infoKey: ItemSettingsInfoKey.enableItem,
          onChanged: (val) =>
              onPatch((s) => s.copyWith(enableItem: val ?? false)),
        ),
        Padding(
          padding: const EdgeInsets.only(
            left: ItemSettingsRowMetrics.checkboxLeadingWidth,
            top: AppSpacing.sm,
            bottom: AppSpacing.sm,
          ),
          child: Row(
            children: [
              Text(
                'What do you sell?',
                style: AppTypography.inter(
                  fontSize: AppTypography.bodyMediumSize,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              SettingsInfoHoverIcon(
                heading: 'What do you sell?',
                sections: ItemSettingsInfoCatalog.sectionsFor(
                  ItemSettingsInfoKey.whatDoYouSell,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(
            left: ItemSettingsRowMetrics.checkboxLeadingWidth,
            bottom: AppSpacing.sm,
          ),
          child: DropdownButtonFormField<String>(
            key: ValueKey('${settings.itemTypeScope.name}-$_scopeResetNonce'),
            value: settings.itemTypeScope.vyaparLabel,
            decoration: InputDecoration(
              isDense: true,
              border: OutlineInputBorder(borderRadius: AppRadius.smBorder),
            ),
            items: [
              for (final scope in ItemTypeScope.values)
                DropdownMenuItem(
                  value: scope.vyaparLabel,
                  child: Text(scope.vyaparLabel),
                ),
            ],
            onChanged: settings.enableItem
                ? (label) {
                    if (label == null) return;
                    _onScopeChanged(label);
                  }
                : null,
          ),
        ),
        ItemSettingsVyaparCheckboxRow(
          label: 'Barcode Scan',
          value: settings.barcodeScanningEnabled,
          infoKey: ItemSettingsInfoKey.barcodeScan,
          onChanged: settings.enableItem
              ? (val) => onPatch(
                  (s) => s.copyWith(barcodeScanningEnabled: val ?? false),
                )
              : null,
        ),
        if (settings.barcodeScanningEnabled)
          ItemSettingsVyaparCheckboxRow(
            label: 'Direct Barcode Scan',
            value: v.directBarcodeScan,
            infoKey: ItemSettingsInfoKey.directBarcodeScan,
            onChanged: settings.enableItem
                ? (val) => onPatch(
                    (s) => s
                        .copyWithVyapar(
                          (vy) => vy.copyWith(directBarcodeScan: val ?? false),
                        )
                        .copyWith(mobilePosDefaultBilling: val ?? false),
                  )
                : null,
          ),
      ],
    );
  }
}

class _ItemSettingsInventoryTab extends StatelessWidget {
  const _ItemSettingsInventoryTab({
    required this.settings,
    required this.onPatch,
  });

  final ItemSettings settings;
  final Future<void> Function(ItemSettingsUpdater) onPatch;

  @override
  Widget build(BuildContext context) {
    final v = settings.vyapar;
    return GeneralSettingsSectionCard(
      title: 'Inventory',
      children: [
        ItemSettingsVyaparCheckboxRow(
          label: 'Stock Maintenance',
          value: settings.stockMaintenance,
          infoKey: ItemSettingsInfoKey.stockMaintenance,
          onChanged: settings.enableItem
              ? (val) =>
                    onPatch((s) => s.copyWith(stockMaintenance: val ?? false))
              : null,
        ),
        ItemSettingsVyaparCheckboxRow(
          label: 'Manufacturing',
          value: settings.manufacturing,
          infoKey: ItemSettingsInfoKey.manufacturing,
          onChanged: settings.enableItem
              ? (val) => onPatch((s) => s.copyWith(manufacturing: val ?? false))
              : null,
        ),
        ItemSettingsVyaparCheckboxRow(
          label: 'Show Low Stock Dialog',
          value: v.showLowStockDialog,
          infoKey: ItemSettingsInfoKey.showLowStockDialog,
          onChanged: settings.enableItem
              ? (val) => onPatch(
                  (s) => s.copyWithVyapar(
                    (vy) => vy.copyWith(
                      showLowStockDialog: val ?? false,
                      lowStockDialogSuppressed: val == true
                          ? false
                          : vy.lowStockDialogSuppressed,
                    ),
                  ),
                )
              : null,
        ),
        const ExpiryTrackingSettingsRows(),
      ],
    );
  }
}

class _ItemSettingsUnitsTab extends StatelessWidget {
  const _ItemSettingsUnitsTab({
    required this.settings,
    required this.onPatch,
    required this.units,
  });

  final ItemSettings settings;
  final Future<void> Function(ItemSettingsUpdater) onPatch;
  final List<InventoryUnit> units;

  @override
  Widget build(BuildContext context) {
    return GeneralSettingsSectionCard(
      title: 'Units & categories',
      children: [
        ItemSettingsVyaparCheckboxRow(
          label: 'Items Unit',
          value: settings.itemUnits,
          infoKey: ItemSettingsInfoKey.itemsUnit,
          onChanged: settings.enableItem
              ? (val) => onPatch((s) => s.copyWith(itemUnits: val ?? false))
              : null,
        ),
        ItemSettingsVyaparCheckboxRow(
          label: 'Default Unit',
          value: settings.defaultUnitEnabled,
          infoKey: ItemSettingsInfoKey.defaultUnit,
          trailing: settings.defaultUnitEnabled
              ? ItemSettingsVyaparLink(
                  label: 'Change Default Unit',
                  onTap: () =>
                      _pickDefaultUnits(context, units, settings, onPatch),
                )
              : null,
          onChanged: settings.enableItem
              ? (val) async {
                  final enabled = val ?? false;
                  await onPatch((s) => s.copyWith(defaultUnitEnabled: enabled));
                  if (enabled && context.mounted) {
                    await _pickDefaultUnits(context, units, settings, onPatch);
                  }
                }
              : null,
        ),
        ItemSettingsVyaparCheckboxRow(
          label: 'Item Category',
          value: settings.itemCategory,
          infoKey: ItemSettingsInfoKey.itemCategory,
          onChanged: settings.enableItem
              ? (val) => onPatch((s) => s.copyWith(itemCategory: val ?? false))
              : null,
        ),
      ],
    );
  }

  Future<void> _pickDefaultUnits(
    BuildContext context,
    List<InventoryUnit> units,
    ItemSettings settings,
    Future<void> Function(ItemSettingsUpdater) onPatch,
  ) async {
    final result = await showSelectUnitDialog(
      context,
      title: 'Select Default Unit',
      initialBaseUnitId: settings.defaultUnitId,
      initialSecondaryUnitId: settings.vyapar.defaultSecondaryUnitId,
    );
    if (result == null) return;
    await onPatch(
      (s) => s
          .copyWith(
            defaultUnitId: result.baseUnitId,
            defaultUnitEnabled: true,
            clearDefaultUnitId: result.baseUnitId == null,
          )
          .copyWithVyapar(
            (vy) => vy.copyWith(
              defaultSecondaryUnitId: result.secondaryUnitId,
              clearDefaultSecondaryUnitId: result.secondaryUnitId == null,
            ),
          ),
    );
  }
}

class _ItemSettingsPricingTab extends StatelessWidget {
  const _ItemSettingsPricingTab({
    required this.settings,
    required this.onPatch,
  });

  final ItemSettings settings;
  final Future<void> Function(ItemSettingsUpdater) onPatch;

  @override
  Widget build(BuildContext context) {
    return GeneralSettingsSectionCard(
      title: 'Pricing & tax',
      children: [
        ItemSettingsVyaparCheckboxRow(
          label: 'Party Wise Item Rate',
          value: settings.partyWiseItemRate,
          infoKey: ItemSettingsInfoKey.partyWiseItemRate,
          onChanged: settings.enableItem
              ? (val) =>
                    onPatch((s) => s.copyWith(partyWiseItemRate: val ?? false))
              : null,
        ),
        ItemSettingsVyaparCheckboxRow(
          label: 'Item wise Tax',
          value: settings.itemWiseTax,
          infoKey: ItemSettingsInfoKey.itemWiseTax,
          onChanged: settings.enableItem
              ? (val) => onPatch((s) => s.copyWith(itemWiseTax: val ?? false))
              : null,
        ),
        ItemSettingsVyaparCheckboxRow(
          label: 'Item wise Discount',
          value: settings.itemWiseDiscount,
          infoKey: ItemSettingsInfoKey.itemWiseDiscount,
          onChanged: settings.enableItem
              ? (val) =>
                    onPatch((s) => s.copyWith(itemWiseDiscount: val ?? false))
              : null,
        ),
        ItemSettingsVyaparCheckboxRow(
          label: 'Update Sale Price from Transaction',
          value: settings.updateSalePriceFromTxn,
          infoKey: ItemSettingsInfoKey.updateSalePriceFromTxn,
          onChanged: settings.enableItem
              ? (val) => onPatch(
                  (s) => s.copyWith(updateSalePriceFromTxn: val ?? false),
                )
              : null,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs + 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(
                width: ItemSettingsRowMetrics.checkboxLeadingWidth,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Quantity',
                          style: AppTypography.inter(
                            fontSize: AppTypography.bodyMediumSize,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        SettingsInfoHoverIcon(
                          heading: 'Quantity (upto Decimal Places)',
                          sections: ItemSettingsInfoCatalog.sectionsFor(
                            ItemSettingsInfoKey.quantityDecimalPlaces,
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: [
                        Text(
                          '(upto Decimal Places)',
                          style: AppTypography.inter(
                            fontSize: AppTypography.captionSize,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        ItemSettingsQuantityStepper(
                          value: settings.quantityDecimalPlaces,
                          onChanged: settings.enableItem
                              ? (n) => onPatch(
                                  (s) => s.copyWith(quantityDecimalPlaces: n),
                                )
                              : (_) {},
                        ),
                        Text(
                          'e.g. ${ItemQuantityInput.exampleText(settings.quantityDecimalPlaces)}',
                          style: AppTypography.inter(
                            fontSize: AppTypography.captionSize,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        ItemSettingsVyaparCheckboxRow(
          label: 'Wholesale Price',
          value: settings.wholesalePrice,
          infoKey: ItemSettingsInfoKey.wholesalePrice,
          onChanged: settings.enableItem
              ? (val) =>
                    onPatch((s) => s.copyWith(wholesalePrice: val ?? false))
              : null,
        ),
      ],
    );
  }
}

class _ItemSettingsFieldsTab extends StatelessWidget {
  const _ItemSettingsFieldsTab({
    required this.settings,
    required this.onPatch,
  });

  final ItemSettings settings;
  final Future<void> Function(ItemSettingsUpdater) onPatch;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GeneralSettingsSectionCard(
          title: 'Additional Item Fields',
          children: [
            ItemSettingsAdditionalFieldsSection(
              settings: settings,
              onPatch: onPatch,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        GeneralSettingsSectionCard(
          title: 'Item Custom Fields',
          children: [
            OutlinedButton(
              onPressed: () async {
                final saved = await showItemCustomFieldsDialog(
                  context: context,
                  initial: settings.vyapar.customFields,
                );
                if (saved == null) return;
                await onPatch(
                  (s) => s.copyWithVyapar(
                    (vy) => vy.copyWith(customFields: saved),
                  ),
                );
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary),
              ),
              child: const Text('Add Custom Fields >'),
            ),
          ],
        ),
      ],
    );
  }
}
