import 'package:billing_baba/core/theme/app_gradients.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/core/theme/list_panel_theme.dart';
import 'package:billing_baba/features/inventory/application/inventory_categories_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_item_sold_quantity_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_search_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_stock_calculator.dart';
import 'package:billing_baba/features/inventory/application/inventory_units_provider.dart';
import 'package:billing_baba/features/inventory/inventory_constants.dart';
import 'package:billing_baba/features/inventory/models/bulk_item_update_payload.dart';
import 'package:billing_baba/features/inventory/models/category_model.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/bulk_update_items_grid_panel.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_list_header.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_search_field.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_stock_utils.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:billing_baba/features/inventory/utils/inventory_item_catalog_status.dart';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _dialogWidth = 920.0;
const _dialogHeight = 600.0;
const _catalogStatusDialogMinWidth = 768.0;
const _catalogStatusDialogMaxWidth = 944.0;
const _catalogStatusDialogMinHeight = 620.0;
const _catalogStatusDialogMaxHeight = 760.0;
const _catalogStatusDialogMargin = 48.0;
const _catalogStatusCheckboxWidth = 44.0;
const _catalogStatusQuantityColumnWidth = 112.0;
const _catalogStatusQuantityColumnTrailingPadding = 14.0;
const _catalogStatusQtySoldGapWidth = 64.0;
const _catalogStatusSoldColumnWidth = 252.0;
const _catalogStatusDialogWidthScaleCompact = 0.8;
const _sidebarWidth = 280.0;

const _bulkItemNameFontSize = 13.0;
const _bulkItemCodeFontSize = 11.0;
const _bulkItemNameCodeGap = 6.0;
const _bulkItemRowPaddingV = 10.0;
const _bulkItemRowPaddingH = 12.0;

Future<void> showBulkInactiveItemsDialog(
  BuildContext context, {
  required ItemType itemType,
}) {
  return _showBulkCatalogStatusItemsDialog(
    context,
    itemType: itemType,
    markActive: false,
  );
}

Future<void> showBulkActiveItemsDialog(
  BuildContext context, {
  required ItemType itemType,
}) {
  return _showBulkCatalogStatusItemsDialog(
    context,
    itemType: itemType,
    markActive: true,
  );
}

Future<void> _showBulkCatalogStatusItemsDialog(
  BuildContext context, {
  required ItemType itemType,
  required bool markActive,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _BulkCatalogStatusDialog(
      title: markActive ? 'Bulk Active' : 'Bulk Inactive',
      description: markActive
          ? 'Selected items will be marked active again.'
          : 'Selected items will be marked inactive and hidden from billing flows.',
      itemType: itemType,
      active: markActive,
      itemFilter: markActive
          ? isCatalogInactiveItem
          : (item) => !isCatalogInactiveItem(item),
      emptyMessage: markActive
          ? 'No inactive items to update'
          : 'No active items to update',
    ),
  );
}

Future<void> showBulkAssignCodeDialog(
  BuildContext context, {
  required ItemType itemType,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _BulkAssignCodeDialog(itemType: itemType),
  );
}

Future<void> showBulkAssignUnitsDialog(
  BuildContext context, {
  required ItemType itemType,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _BulkAssignUnitsDialog(itemType: itemType),
  );
}

Future<void> showBulkUpdateItemsDialog(
  BuildContext context, {
  required ItemType itemType,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => BulkUpdateItemsPanel(itemType: itemType),
  );
}

Future<bool> showBulkUpdateConfirmation(
  BuildContext context, {
  required List<InventoryItem> items,
  required BulkItemUpdatePayload payload,
  required List<InventoryCategory> categories,
}) async {
  final changes = <String>[
    if (payload.salePrice != null) 'Sale price: ₹${payload.salePrice}',
    if (payload.purchasePrice != null)
      'Purchase price: ₹${payload.purchasePrice}',
    if (payload.mrp != null) 'MRP: ₹${payload.mrp}',
    if (payload.hsnCode != null) 'HSN / SAC code: ${payload.hsnCode}',
    if (payload.clearCategory) 'Category: Remove category',
    if (payload.categoryId != null)
      'Category: ${_bulkCategoryLabel(payload.categoryId!, categories)}',
  ];
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => _BulkUpdateConfirmationDialog(
      items: items,
      changes: changes,
    ),
  );
  return confirmed == true;
}

String _bulkCategoryLabel(
  String categoryId,
  List<InventoryCategory> categories,
) {
  if (categoryId == uncategorizedCategoryId) return 'Uncategorized';
  for (final category in categories) {
    if (category.id == categoryId) return category.name;
  }
  return 'Selected category';
}

class _BulkUpdateConfirmationDialog extends StatelessWidget {
  const _BulkUpdateConfirmationDialog({
    required this.items,
    required this.changes,
  });

  final List<InventoryItem> items;
  final List<String> changes;

  @override
  Widget build(BuildContext context) {
    final preview = items.take(5).toList();
    final remaining = items.length - preview.length;
    final itemLabel = items.length == 1 ? '1 item' : '${items.length} items';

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
                'Confirm update',
                style: AppTypography.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Update $itemLabel with these changes? Other fields will stay as they are.',
                style: AppTypography.inter(
                  fontSize: 14,
                  height: 1.4,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Items',
                style: AppTypography.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              for (final item in preview)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              if (remaining > 0)
                Text(
                  '+ $remaining more',
                  style: AppTypography.inter(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                'Changes',
                style: AppTypography.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFF8F6FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE4DCF8)),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final change in changes)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Text(
                            change,
                            style: AppTypography.inter(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: Text(
                      'Cancel',
                      style: AppTypography.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF667085),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () => Navigator.of(context).pop(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(LucideIcons.pencil, size: 16),
                    label: const Text('Update Items'),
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

class _BulkCatalogStatusDialog extends ConsumerStatefulWidget {
  const _BulkCatalogStatusDialog({
    required this.title,
    required this.description,
    required this.itemType,
    required this.active,
    required this.itemFilter,
    required this.emptyMessage,
  });

  final String title;
  final String description;
  final ItemType itemType;
  final bool active;
  final bool Function(InventoryItem item) itemFilter;
  final String emptyMessage;

  @override
  ConsumerState<_BulkCatalogStatusDialog> createState() =>
      _BulkCatalogStatusDialogState();
}

class _BulkCatalogStatusDialogState
    extends ConsumerState<_BulkCatalogStatusDialog> {
  final _selectedIds = <String>{};
  var _isSaving = false;

  List<InventoryItem> _eligibleItems(List<InventoryItem> all) {
    return all
        .where(
          (item) => item.type == widget.itemType && widget.itemFilter(item),
        )
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  Future<void> _apply(List<InventoryItem> selected) async {
    if (selected.isEmpty || _isSaving) return;
    setState(() => _isSaving = true);
    final error = await ref
        .read(inventoryItemsProvider.notifier)
        .bulkSetCatalogActive(items: selected, active: widget.active);
    if (!mounted) return;
    setState(() => _isSaving = false);
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${selected.length} item(s) marked ${widget.active ? 'active' : 'inactive'}.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allItems = ref.watch(inventoryItemListProvider);
    final eligible = _eligibleItems(allItems);
    final selected = eligible.where((i) => _selectedIds.contains(i.id)).toList();

    return _BulkCatalogStatusTableShell(
      title: widget.title,
      items: eligible,
      emptyMessage: widget.emptyMessage,
      selectedIds: _selectedIds,
      onSelectionChanged: (ids) => setState(() {
        _selectedIds
          ..clear()
          ..addAll(ids);
      }),
      showQuantityColumn: widget.itemType == ItemType.product,
      showSoldColumn: widget.itemType == ItemType.product,
      infoBannerText: widget.active
          ? 'Showing only inactive items'
          : 'Showing only active items',
      primaryLabel: widget.active ? 'Mark as Active' : 'Mark as Inactive',
      destructivePrimary: true,
      isSaving: _isSaving,
      onPrimary: selected.isEmpty ? null : () => _apply(selected),
    );
  }
}

class _BulkAssignCodeDialog extends ConsumerStatefulWidget {
  const _BulkAssignCodeDialog({required this.itemType});

  final ItemType itemType;

  @override
  ConsumerState<_BulkAssignCodeDialog> createState() =>
      _BulkAssignCodeDialogState();
}

class _BulkAssignCodeDialogState extends ConsumerState<_BulkAssignCodeDialog> {
  final _selectedIds = <String>{};
  var _isSaving = false;

  bool _itemHasNoCode(InventoryItem item) {
    final code = item.barcode?.trim();
    return code == null || code.isEmpty;
  }

  List<InventoryItem> _eligibleItems(List<InventoryItem> all) {
    return all
        .where(
          (item) => item.type == widget.itemType && _itemHasNoCode(item),
        )
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  Future<void> _apply(List<InventoryItem> selected) async {
    if (selected.isEmpty || _isSaving) return;
    setState(() => _isSaving = true);
    final error = await ref
        .read(inventoryItemsProvider.notifier)
        .bulkAssignBarcodes(
          items: selected,
          onlyWithoutBarcode: true,
        );
    if (!mounted) return;
    setState(() => _isSaving = false);
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Barcodes assigned to ${selected.length} item(s).'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final eligible = _eligibleItems(ref.watch(inventoryItemListProvider));
    final selected =
        eligible.where((i) => _selectedIds.contains(i.id)).toList();

    return _BulkCatalogStatusTableShell(
      title: 'Bulk Assign Code',
      items: eligible,
      emptyMessage: 'No items without a code',
      selectedIds: _selectedIds,
      onSelectionChanged: (ids) => setState(() {
        _selectedIds
          ..clear()
          ..addAll(ids);
      }),
      showQuantityColumn: widget.itemType == ItemType.product,
      showSoldColumn: false,
      infoBannerText: "Showing items that don't have item code",
      primaryLabel: 'Assign Code',
      destructivePrimary: true,
      isSaving: _isSaving,
      dialogWidthScale: _catalogStatusDialogWidthScaleCompact,
      onPrimary: selected.isEmpty ? null : () => _apply(selected),
    );
  }
}

class _BulkAssignUnitsDialog extends ConsumerStatefulWidget {
  const _BulkAssignUnitsDialog({required this.itemType});

  final ItemType itemType;

  @override
  ConsumerState<_BulkAssignUnitsDialog> createState() =>
      _BulkAssignUnitsDialogState();
}

class _BulkAssignUnitsDialogState
    extends ConsumerState<_BulkAssignUnitsDialog> {
  final _selectedIds = <String>{};
  String? _baseUnitId;
  String? _secondaryUnitId;
  var _isSaving = false;

  List<InventoryItem> _eligibleItems(List<InventoryItem> all) {
    return all.where((item) => item.type == widget.itemType).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  Future<void> _apply(List<InventoryItem> selected) async {
    final units =
        ref.read(inventoryUnitsProvider).value ?? const <InventoryUnit>[];
    final baseUnit = units.where((u) => u.id == _baseUnitId).firstOrNull;
    if (baseUnit == null || selected.isEmpty || _isSaving) return;

    setState(() => _isSaving = true);
    final error = await ref
        .read(inventoryItemsProvider.notifier)
        .bulkAssignUnits(
          items: selected,
          baseUnitShortName: baseUnit.shortName,
          secondaryUnitId: _secondaryUnitId,
        );
    if (!mounted) return;
    setState(() => _isSaving = false);
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    Navigator.of(context).pop();
    final secondaryUnit =
        units.where((u) => u.id == _secondaryUnitId).firstOrNull;
    final secondaryLabel = secondaryUnit == null
        ? ''
        : ' with secondary unit "${secondaryUnit.shortName}"';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Units updated on ${selected.length} item(s)$secondaryLabel.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final units =
        ref.watch(inventoryUnitsProvider).value ?? const <InventoryUnit>[];
    final eligible = _eligibleItems(ref.watch(inventoryItemListProvider));
    final selected = eligible.where((i) => _selectedIds.contains(i.id));

    return _BulkCatalogStatusTableShell(
      title: 'Assign Units',
      items: eligible,
      emptyMessage: 'No items available',
      selectedIds: _selectedIds,
      onSelectionChanged: (ids) => setState(() {
        _selectedIds
          ..clear()
          ..addAll(ids);
      }),
      showQuantityColumn: widget.itemType == ItemType.product,
      showSoldColumn: false,
      dialogWidthScale: _catalogStatusDialogWidthScaleCompact,
      infoBannerText: 'Select items and assign base and secondary units',
      primaryLabel: 'Assign units',
      destructivePrimary: true,
      isSaving: _isSaving,
      onPrimary: _baseUnitId == null || selected.isEmpty
          ? null
          : () => _apply(selected.toList()),
      header: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _BulkUnitDropdown(
              label: 'Base unit',
              unitId: _baseUnitId,
              units: units,
              onChanged: (value) => setState(() {
                _baseUnitId = value;
                if (_secondaryUnitId == value) {
                  _secondaryUnitId = null;
                }
              }),
            ),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: _BulkUnitDropdown(
              label: 'Secondary unit',
              unitId: _secondaryUnitId,
              units: units,
              excludeUnitId: _baseUnitId,
              allowNone: true,
              onChanged: (value) => setState(() => _secondaryUnitId = value),
            ),
          ),
        ],
      ),
    );
  }
}

class _BulkUnitDropdown extends StatefulWidget {
  const _BulkUnitDropdown({
    required this.label,
    required this.unitId,
    required this.units,
    required this.onChanged,
    this.excludeUnitId,
    this.allowNone = false,
  });

  final String label;
  final String? unitId;
  final List<InventoryUnit> units;
  final ValueChanged<String?> onChanged;
  final String? excludeUnitId;
  final bool allowNone;

  @override
  State<_BulkUnitDropdown> createState() => _BulkUnitDropdownState();
}

class _BulkUnitDropdownState extends State<_BulkUnitDropdown> {
  static const _defaultTriggerWidth = 280.0;
  static const _triggerHeight = 40.0;
  static const _itemHeight = 40.0;
  static const _maxMenuHeight = 220.0;

  final MenuController _menuController = MenuController();

  static final TextStyle _valueTextStyle = AppTypography.inter(
    fontSize: AppTypography.bodySmallSize,
    height: 1.35,
    color: AppColors.textPrimary,
  );

  List<InventoryUnit> get _selectableUnits {
    final excluded = widget.excludeUnitId;
    if (excluded == null) return widget.units;
    return widget.units.where((unit) => unit.id != excluded).toList();
  }

  InventoryUnit? get _selectedUnit =>
      widget.units.where((unit) => unit.id == widget.unitId).firstOrNull;

  void _toggleMenu() {
    if (_selectableUnits.isEmpty && !widget.allowNone) return;
    setState(() {
      if (_menuController.isOpen) {
        _menuController.close();
      } else {
        _menuController.open();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedUnit;
    final selectableUnits = _selectableUnits;
    final menuItemCount = selectableUnits.length + (widget.allowNone ? 1 : 0);
    final menuHeight = math.min(menuItemCount * _itemHeight, _maxMenuHeight);
    final placeholder = widget.allowNone ? 'None' : 'Select unit';

    return LayoutBuilder(
      builder: (context, constraints) {
        final triggerWidth =
            constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : _defaultTriggerWidth;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.label,
              style: AppTypography.inter(
                fontSize: AppTypography.bodySmallSize,
                fontWeight: FontWeight.w500,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            MenuAnchor(
              controller: _menuController,
              useRootOverlay: true,
              consumeOutsideTap: true,
              alignmentOffset: const Offset(0, 4),
              style: MenuStyle(
                backgroundColor: const WidgetStatePropertyAll(
                  AppColors.surface,
                ),
                elevation: const WidgetStatePropertyAll(6),
                shadowColor: const WidgetStatePropertyAll(Colors.black26),
                surfaceTintColor: const WidgetStatePropertyAll(
                  Colors.transparent,
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: AppRadius.mdBorder,
                    side: const BorderSide(color: listPanelCardBorder),
                  ),
                ),
                padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                minimumSize: WidgetStatePropertyAll(Size(triggerWidth, 0)),
                maximumSize: WidgetStatePropertyAll(
                  Size(triggerWidth, _maxMenuHeight),
                ),
              ),
              menuChildren: [
                if (menuItemCount == 0)
                  SizedBox(
                    width: triggerWidth,
                    height: _itemHeight,
                    child: const Center(
                      child: Text(
                        'No units available',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  )
                else
                  SizedBox(
                    width: triggerWidth,
                    height: menuHeight,
                    child: ListView.builder(
                      padding: EdgeInsets.zero,
                      itemExtent: _itemHeight,
                      itemCount: menuItemCount,
                      itemBuilder: (context, index) {
                        if (widget.allowNone && index == 0) {
                          final isSelected = widget.unitId == null;
                          return Material(
                            color: isSelected
                                ? listPanelSelectedRowColor
                                : Colors.transparent,
                            child: InkWell(
                              onTap: () {
                                widget.onChanged(null);
                                setState(_menuController.close);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.sm,
                                ),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'None',
                                    style: _valueTextStyle.copyWith(
                                      color: AppColors.textSecondary,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }

                        final unitIndex = widget.allowNone ? index - 1 : index;
                        final unit = selectableUnits[unitIndex];
                        final isSelected = unit.id == widget.unitId;
                        return Material(
                          color: isSelected
                              ? listPanelSelectedRowColor
                              : Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              widget.onChanged(unit.id);
                              setState(_menuController.close);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                              ),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  unit.fullName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: _valueTextStyle.copyWith(
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
              builder: (context, controller, child) {
                final isOpen = controller.isOpen;
                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _toggleMenu,
                    borderRadius: AppRadius.smBorder,
                    child: Ink(
                      height: _triggerHeight,
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: AppRadius.smBorder,
                        border: Border.all(
                          color: isOpen
                              ? AppColors.primary
                              : listPanelCardBorder,
                          width: isOpen ? 1.5 : 1,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                selected?.fullName ?? placeholder,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: selected == null
                                    ? _valueTextStyle.copyWith(
                                        color: AppColors.textSecondary,
                                      )
                                    : _valueTextStyle,
                              ),
                            ),
                            Icon(
                              Icons.keyboard_arrow_down,
                              size: 20,
                              color: isOpen
                                  ? AppColors.primary
                                  : AppColors.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

/// Vyapar-style tabbed bulk update grid (dialog or embedded).
class BulkUpdateItemsPanel extends StatelessWidget {
  const BulkUpdateItemsPanel({
    required this.itemType,
    this.embedded = false,
    super.key,
  });

  final ItemType itemType;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    return BulkUpdateItemsGridPanel(
      itemType: itemType,
      embedded: embedded,
    );
  }
}

class _BulkDialogHeroPanel extends StatelessWidget {
  const _BulkDialogHeroPanel({
    required this.title,
    required this.description,
    required this.icon,
  });

  final String title;
  final String description;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _sidebarWidth,
      decoration: const BoxDecoration(gradient: AppGradients.primarySoft),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 22, color: AppColors.primary),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              title,
              style: AppTypography.inter(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
                height: 1.25,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              description,
              style: AppTypography.inter(
                fontSize: AppTypography.bodySmallSize,
                color: AppColors.textSecondary,
                height: 1.45,
              ),
            ),
            const Spacer(),
            Align(
              alignment: Alignment.bottomLeft,
              child: Opacity(
                opacity: 0.35,
                child: Icon(icon, size: 72, color: AppColors.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BulkQuantityBadge extends StatelessWidget {
  const _BulkQuantityBadge({required this.item});

  final InventoryItem item;

  @override
  Widget build(BuildContext context) {
    final metrics = InventoryStockCalculator.metricsFromItem(item);
    final quantity = metrics.physicalQuantity;
    final color = listQuantityColor(quantity, reorderLevel: item.reorderLevel);
    final label = formatQuantityValue(quantity);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: AppTypography.inter(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          height: 1.2,
          color: color,
        ),
      ),
    );
  }
}

enum _CatalogStatusSortField { name, quantity, soldLast90Days }

bool _catalogStatusQuantityColumnAlignEnd({
  required bool showQuantityColumn,
  required bool showSoldColumn,
}) {
  return showQuantityColumn && showSoldColumn;
}

class _BulkCatalogStatusTableShell extends ConsumerStatefulWidget {
  const _BulkCatalogStatusTableShell({
    required this.title,
    required this.items,
    required this.emptyMessage,
    required this.selectedIds,
    required this.onSelectionChanged,
    required this.showQuantityColumn,
    this.showSoldColumn = false,
    this.dialogWidthScale = 1,
    this.header,
    required this.infoBannerText,
    required this.primaryLabel,
    required this.destructivePrimary,
    required this.isSaving,
    required this.onPrimary,
  });

  final String title;
  final List<InventoryItem> items;
  final String emptyMessage;
  final Set<String> selectedIds;
  final ValueChanged<Set<String>> onSelectionChanged;
  final bool showQuantityColumn;
  final bool showSoldColumn;
  final double dialogWidthScale;
  final Widget? header;
  final String infoBannerText;
  final String primaryLabel;
  final bool destructivePrimary;
  final bool isSaving;
  final VoidCallback? onPrimary;

  @override
  ConsumerState<_BulkCatalogStatusTableShell> createState() =>
      _BulkCatalogStatusTableShellState();
}

class _BulkCatalogStatusTableShellState
    extends ConsumerState<_BulkCatalogStatusTableShell> {
  var _searchQuery = '';
  _CatalogStatusSortField _sortField = _CatalogStatusSortField.name;
  var _sortAscending = true;

  List<InventoryItem> get _visibleItems {
    final engine = ref.read(inventorySearchEngineProvider);
    final filtered = searchInventoryItems(
      engine,
      widget.items,
      query: _searchQuery,
    ).toList();

    final soldMap = widget.showSoldColumn
        ? ref.watch(itemQuantitySoldLast90DaysProvider).asData?.value
        : null;

    filtered.sort((a, b) {
      final comparison = switch (_sortField) {
        _CatalogStatusSortField.name => a.name.toLowerCase().compareTo(
          b.name.toLowerCase(),
        ),
        _CatalogStatusSortField.quantity => _itemQuantity(a).compareTo(
          _itemQuantity(b),
        ),
        _CatalogStatusSortField.soldLast90Days => widget.showSoldColumn
            ? _soldQuantity(a.id, soldMap).compareTo(
                _soldQuantity(b.id, soldMap),
              )
            : a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      };
      return _sortAscending ? comparison : -comparison;
    });
    return filtered;
  }

  double _itemQuantity(InventoryItem item) {
    return InventoryStockCalculator.metricsFromItem(item).physicalQuantity;
  }

  double _soldQuantity(String itemId, Map<String, double>? soldMap) {
    return soldMap?[itemId] ?? 0;
  }

  void _toggleSort(_CatalogStatusSortField field) {
    setState(() {
      if (_sortField == field) {
        _sortAscending = !_sortAscending;
      } else {
        _sortField = field;
        _sortAscending = true;
      }
    });
  }

  void _toggleAll(List<InventoryItem> visible) {
    final next = Set<String>.from(widget.selectedIds);
    final allSelected =
        visible.isNotEmpty && visible.every((i) => next.contains(i.id));
    if (allSelected) {
      for (final item in visible) {
        next.remove(item.id);
      }
    } else {
      next.addAll(visible.map((i) => i.id));
    }
    widget.onSelectionChanged(next);
  }

  void _toggleItem(String id) {
    final next = Set<String>.from(widget.selectedIds);
    if (next.contains(id)) {
      next.remove(id);
    } else {
      next.add(id);
    }
    widget.onSelectionChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleItems;
    final allSelected =
        visible.isNotEmpty &&
        visible.every((i) => widget.selectedIds.contains(i.id));
    final soldAsync = widget.showSoldColumn
        ? ref.watch(itemQuantitySoldLast90DaysProvider)
        : null;
    final soldMap = soldAsync?.asData?.value;

    final media = MediaQuery.sizeOf(context);
    final dialogWidth =
        (media.width - _catalogStatusDialogMargin * 2).clamp(
          _catalogStatusDialogMinWidth * widget.dialogWidthScale,
          _catalogStatusDialogMaxWidth * widget.dialogWidthScale,
        );
    final dialogHeight = (media.height - _catalogStatusDialogMargin * 2).clamp(
      _catalogStatusDialogMinHeight,
      _catalogStatusDialogMaxHeight,
    );

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: _catalogStatusDialogMargin,
        vertical: 32,
      ),
      child: ClipRRect(
        borderRadius: AppRadius.lgBorder,
        child: SizedBox(
          width: dialogWidth,
          height: dialogHeight,
          child: Material(
            color: AppColors.surface,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.lg,
                AppSpacing.xl,
                AppSpacing.xl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.title,
                          style: AppTypography.inter(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: widget.isSaving
                            ? null
                            : () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close, size: 20),
                        tooltip: 'Close',
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (widget.header != null) ...[
                    widget.header!,
                    const SizedBox(height: AppSpacing.md),
                  ],
                  InventorySearchField(
                    hint: 'Search items',
                    initialValue: _searchQuery,
                    onChanged: (query) => setState(() => _searchQuery = query),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _CatalogStatusTableHeader(
                    allSelected: allSelected,
                    hasItems: visible.isNotEmpty,
                    sortField: _sortField,
                    sortAscending: _sortAscending,
                    showQuantityColumn: widget.showQuantityColumn,
                    showSoldColumn: widget.showSoldColumn,
                    onSelectAll: () => _toggleAll(visible),
                    onSortName: () => _toggleSort(_CatalogStatusSortField.name),
                    onSortQuantity: () =>
                        _toggleSort(_CatalogStatusSortField.quantity),
                    onSortSold: () =>
                        _toggleSort(_CatalogStatusSortField.soldLast90Days),
                  ),
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(color: inventoryCardBorder),
                          right: BorderSide(color: inventoryCardBorder),
                          bottom: BorderSide(color: inventoryCardBorder),
                        ),
                      ),
                      child: visible.isEmpty
                          ? Center(
                              child: Text(
                                widget.emptyMessage,
                                style: InventoryStyles.emptyStateStyle,
                              ),
                            )
                          : ListView.builder(
                              itemCount: visible.length,
                              itemBuilder: (context, index) {
                                final item = visible[index];
                                final isSelected = widget.selectedIds.contains(
                                  item.id,
                                );
                                final soldQty = widget.showSoldColumn &&
                                        soldAsync != null &&
                                        soldAsync.isLoading
                                    ? null
                                    : widget.showSoldColumn
                                    ? _soldQuantity(item.id, soldMap)
                                    : null;
                                return _CatalogStatusItemRow(
                                  item: item,
                                  isSelected: isSelected,
                                  showQuantityColumn:
                                      widget.showQuantityColumn,
                                  showSoldColumn: widget.showSoldColumn,
                                  quantity: _itemQuantity(item),
                                  soldLast90Days: soldQty,
                                  onToggle: () => _toggleItem(item.id),
                                );
                              },
                            ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: _BulkCatalogInfoBanner(
                        text: widget.infoBannerText,
                      )),
                      const SizedBox(width: AppSpacing.md),
                      OutlinedButton(
                        onPressed: widget.isSaving
                            ? null
                            : () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textPrimary,
                          backgroundColor: const Color(0xFFF5F5F5),
                          side: const BorderSide(color: inventoryCardBorder),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      widget.isSaving
                          ? FilledButton(
                              onPressed: null,
                              style: FilledButton.styleFrom(
                                backgroundColor: widget.destructivePrimary
                                    ? inventoryNegativeColor
                                    : AppColors.primary,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 12,
                                ),
                              ),
                              child: const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                            )
                          : FilledButton(
                              onPressed: widget.onPrimary,
                              style: FilledButton.styleFrom(
                                backgroundColor: widget.destructivePrimary
                                    ? inventoryNegativeColor
                                    : AppColors.primary,
                                disabledBackgroundColor:
                                    (widget.destructivePrimary
                                            ? inventoryNegativeColor
                                            : AppColors.primary)
                                        .withValues(alpha: 0.4),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              child: Text(
                                widget.primaryLabel,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BulkCatalogInfoBanner extends StatelessWidget {
  const _BulkCatalogInfoBanner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.info_outline,
            size: 18,
            color: AppColors.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: AppTypography.inter(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CatalogStatusTableHeader extends StatelessWidget {
  const _CatalogStatusTableHeader({
    required this.allSelected,
    required this.hasItems,
    required this.sortField,
    required this.sortAscending,
    required this.showQuantityColumn,
    this.showSoldColumn = false,
    required this.onSelectAll,
    required this.onSortName,
    required this.onSortQuantity,
    required this.onSortSold,
  });

  final bool allSelected;
  final bool hasItems;
  final _CatalogStatusSortField sortField;
  final bool sortAscending;
  final bool showQuantityColumn;
  final bool showSoldColumn;
  final VoidCallback onSelectAll;
  final VoidCallback onSortName;
  final VoidCallback onSortQuantity;
  final VoidCallback onSortSold;

  List<int> get _flexValues => [
    0,
    inventoryListPrimaryColumnFlex,
    if (showQuantityColumn) 0,
    if (showQuantityColumn && showSoldColumn) 0,
    if (showSoldColumn) 0,
  ];

  List<double?> get _fixedWidths => [
    _catalogStatusCheckboxWidth,
    null,
    if (showQuantityColumn) _catalogStatusQuantityColumnWidth,
    if (showQuantityColumn && showSoldColumn) _catalogStatusQtySoldGapWidth,
    if (showSoldColumn) _catalogStatusSoldColumnWidth,
  ];

  List<bool> get _alignEnds {
    final quantityAlignEnd = _catalogStatusQuantityColumnAlignEnd(
      showQuantityColumn: showQuantityColumn,
      showSoldColumn: showSoldColumn,
    );
    return [
      false,
      false,
      if (showQuantityColumn) quantityAlignEnd,
      if (showQuantityColumn && showSoldColumn) false,
      if (showSoldColumn) true,
    ];
  }

  bool get _quantityHeaderAlignEnd => _catalogStatusQuantityColumnAlignEnd(
    showQuantityColumn: showQuantityColumn,
    showSoldColumn: showSoldColumn,
  );

  EdgeInsets get _quantityColumnTrailingPadding =>
      _quantityHeaderAlignEnd
      ? EdgeInsets.zero
      : const EdgeInsets.only(
          right: _catalogStatusQuantityColumnTrailingPadding,
        );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F5F5),
        border: Border.all(color: inventoryCardBorder),
      ),
      child: SizedBox(
        height: inventoryListHeaderHeight,
        child: InventoryListRowLayout(
          flexValues: _flexValues,
          fixedWidths: _fixedWidths,
          alignEnds: _alignEnds,
          showColumnSeparators: false,
          trailing: const SizedBox.shrink(),
          cellVerticalPadding: const EdgeInsets.symmetric(vertical: 10),
          children: [
            Checkbox(
              value: allSelected && hasItems,
              tristate: true,
              onChanged: hasItems ? (_) => onSelectAll() : null,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              activeColor: inventoryTabActiveColor,
            ),
            _CatalogStatusSortableHeaderCell(
              label: 'Item Name',
              isActive: sortField == _CatalogStatusSortField.name,
              ascending: sortAscending,
              onTap: onSortName,
            ),
            if (showQuantityColumn)
              Padding(
                padding: _quantityColumnTrailingPadding,
                child: _CatalogStatusSortableHeaderCell(
                  label: 'Quantity',
                  isActive: sortField == _CatalogStatusSortField.quantity,
                  ascending: sortAscending,
                  onTap: onSortQuantity,
                  alignEnd: _quantityHeaderAlignEnd,
                ),
              ),
            if (showQuantityColumn && showSoldColumn) const SizedBox.shrink(),
            if (showSoldColumn)
              _CatalogStatusSortableHeaderCell(
                label: 'Quantity Sold in Last 90 Days',
                isActive: sortField == _CatalogStatusSortField.soldLast90Days,
                ascending: sortAscending,
                onTap: onSortSold,
                alignEnd: true,
              ),
          ],
        ),
      ),
    );
  }
}

class _CatalogStatusSortableHeaderCell extends StatelessWidget {
  const _CatalogStatusSortableHeaderCell({
    required this.label,
    required this.isActive,
    required this.ascending,
    required this.onTap,
    this.alignEnd = false,
  });

  final String label;
  final bool isActive;
  final bool ascending;
  final VoidCallback onTap;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment:
            alignEnd ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              textAlign: alignEnd ? TextAlign.right : TextAlign.left,
              overflow: TextOverflow.ellipsis,
              style: InventoryStyles.listHeaderStyle,
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            isActive
                ? (ascending ? Icons.arrow_upward : Icons.arrow_downward)
                : Icons.swap_vert,
            size: 14,
            color: Colors.grey.shade500,
          ),
        ],
      ),
    );
  }
}

class _CatalogStatusItemRow extends StatelessWidget {
  const _CatalogStatusItemRow({
    required this.item,
    required this.isSelected,
    required this.showQuantityColumn,
    this.showSoldColumn = false,
    required this.quantity,
    required this.soldLast90Days,
    required this.onToggle,
  });

  final InventoryItem item;
  final bool isSelected;
  final bool showQuantityColumn;
  final bool showSoldColumn;
  final double quantity;
  final double? soldLast90Days;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final quantityAlignEnd = _catalogStatusQuantityColumnAlignEnd(
      showQuantityColumn: showQuantityColumn,
      showSoldColumn: showSoldColumn,
    );
    final quantityTrailingPadding = quantityAlignEnd
        ? EdgeInsets.zero
        : const EdgeInsets.only(
            right: _catalogStatusQuantityColumnTrailingPadding,
          );
    final quantityColor = listQuantityColor(
      quantity,
      reorderLevel: item.reorderLevel,
    );

    return Material(
      color: isSelected ? inventorySelectedRowColor : Colors.transparent,
      child: InkWell(
        onTap: onToggle,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: inventoryCardBorder)),
          ),
          child: SizedBox(
            height: 44,
            child: InventoryListRowLayout(
              flexValues: [
                0,
                inventoryListPrimaryColumnFlex,
                if (showQuantityColumn) 0,
                if (showQuantityColumn && showSoldColumn) 0,
                if (showSoldColumn) 0,
              ],
              fixedWidths: [
                _catalogStatusCheckboxWidth,
                null,
                if (showQuantityColumn) _catalogStatusQuantityColumnWidth,
                if (showQuantityColumn && showSoldColumn)
                  _catalogStatusQtySoldGapWidth,
                if (showSoldColumn) _catalogStatusSoldColumnWidth,
              ],
              alignEnds: [
                false,
                false,
                if (showQuantityColumn) quantityAlignEnd,
                if (showQuantityColumn && showSoldColumn) false,
                if (showSoldColumn) true,
              ],
              showColumnSeparators: false,
              trailing: const SizedBox.shrink(),
              cellVerticalPadding: const EdgeInsets.symmetric(vertical: 10),
              children: [
                Checkbox(
                  value: isSelected,
                  onChanged: (_) => onToggle(),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  activeColor: inventoryTabActiveColor,
                ),
                Text(
                  item.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (showQuantityColumn)
                  Padding(
                    padding: quantityTrailingPadding,
                    child: Text(
                      formatQuantityValue(quantity),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign:
                          quantityAlignEnd ? TextAlign.right : TextAlign.left,
                      style: TextStyle(fontSize: 13, color: quantityColor),
                    ),
                  ),
                if (showQuantityColumn && showSoldColumn)
                  const SizedBox.shrink(),
                if (showSoldColumn)
                  Text(
                    soldLast90Days == null
                        ? '—'
                        : formatQuantityValue(soldLast90Days!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textPrimary,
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

class _BulkDialogItemRow extends StatefulWidget {
  const _BulkDialogItemRow({
    required this.item,
    required this.isSelected,
    required this.showQuantityBadge,
    required this.onToggle,
  });

  final InventoryItem item;
  final bool isSelected;
  final bool showQuantityBadge;
  final VoidCallback onToggle;

  @override
  State<_BulkDialogItemRow> createState() => _BulkDialogItemRowState();
}

class _BulkDialogItemRowState extends State<_BulkDialogItemRow> {
  var _isHovered = false;

  Color get _backgroundColor {
    if (widget.isSelected) return listPanelSelectedRowColor;
    if (_isHovered) return listPanelRowHoverColor;
    return Colors.transparent;
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: Material(
        color: _backgroundColor,
        child: InkWell(
          onTap: widget.onToggle,
          hoverColor: Colors.transparent,
          splashColor: AppColors.primary.withValues(alpha: 0.08),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: _bulkItemRowPaddingH,
              vertical: _bulkItemRowPaddingV,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Checkbox(
                    value: widget.isSelected,
                    onChanged: (_) => widget.onToggle(),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.inter(
                          fontSize: _bulkItemNameFontSize,
                          fontWeight: FontWeight.w600,
                          height: 1.45,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (widget.item.barcode != null) ...[
                        const SizedBox(height: _bulkItemNameCodeGap),
                        Text(
                          'Code: ${widget.item.barcode}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.inter(
                            fontSize: _bulkItemCodeFontSize,
                            height: 1.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (widget.showQuantityBadge) ...[
                  const SizedBox(width: AppSpacing.md),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: _BulkQuantityBadge(item: widget.item),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BulkDialogShell extends ConsumerStatefulWidget {
  const _BulkDialogShell({
    required this.title,
    required this.description,
    required this.heroIcon,
    required this.items,
    required this.emptyMessage,
    required this.selectedIds,
    required this.onSelectionChanged,
    required this.primaryLabel,
    required this.onPrimary,
    this.primaryIcon,
    this.showQuantityBadge = false,
    this.isSaving = false,
    this.embedded = false,
    this.resetToken = 0,
    this.onCancel,
    this.header,
    this.footer,
  });

  final String title;
  final String description;
  final IconData heroIcon;
  final List<InventoryItem> items;
  final String emptyMessage;
  final Set<String> selectedIds;
  final ValueChanged<Set<String>> onSelectionChanged;
  final String primaryLabel;
  final IconData? primaryIcon;
  final bool showQuantityBadge;
  final VoidCallback? onPrimary;
  final bool isSaving;
  final bool embedded;
  final int resetToken;
  final VoidCallback? onCancel;
  final Widget? header;
  final Widget? footer;

  @override
  ConsumerState<_BulkDialogShell> createState() => _BulkDialogShellState();
}

class _BulkDialogShellState extends ConsumerState<_BulkDialogShell> {
  var _searchQuery = '';

  @override
  void didUpdateWidget(_BulkDialogShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.resetToken != oldWidget.resetToken) {
      _searchQuery = '';
    }
  }

  List<InventoryItem> get _visibleItems {
    final engine = ref.read(inventorySearchEngineProvider);
    return searchInventoryItems(
      engine,
      widget.items,
      query: _searchQuery,
    ).toList();
  }

  void _toggleAll() {
    final visible = _visibleItems;
    final next = Set<String>.from(widget.selectedIds);
    final allSelected =
        visible.isNotEmpty && visible.every((i) => next.contains(i.id));
    if (allSelected) {
      for (final item in visible) {
        next.remove(item.id);
      }
    } else {
      next.addAll(visible.map((i) => i.id));
    }
    widget.onSelectionChanged(next);
  }

  void _toggleItem(String id) {
    final next = Set<String>.from(widget.selectedIds);
    if (next.contains(id)) {
      next.remove(id);
    } else {
      next.add(id);
    }
    widget.onSelectionChanged(next);
  }

  void _dismiss() {
    final onCancel = widget.onCancel;
    if (onCancel != null) {
      onCancel();
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleItems;
    final allSelected =
        visible.isNotEmpty &&
        visible.every((i) => widget.selectedIds.contains(i.id));

    final primaryIcon = widget.primaryIcon ?? widget.heroIcon;

    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = widget.embedded && constraints.maxWidth < 800;
        final surface = Material(
          color: AppColors.surface,
          clipBehavior: Clip.antiAlias,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!narrow)
                _BulkDialogHeroPanel(
                  title: widget.title,
                  description: widget.description,
                  icon: widget.heroIcon,
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.md,
                    AppSpacing.lg,
                    AppSpacing.lg,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!widget.embedded)
                        Align(
                          alignment: Alignment.centerRight,
                          child: IconButton(
                            onPressed: _dismiss,
                            icon: const Icon(Icons.close, size: 20),
                            tooltip: 'Close',
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                        if (widget.header != null) ...[
                          widget.header!,
                          const SizedBox(height: AppSpacing.md),
                        ],
                        InventorySearchField(
                          hint: 'Search items by name or code...',
                          initialValue: _searchQuery,
                          onChanged: (query) =>
                              setState(() => _searchQuery = query),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: Row(
                            children: [
                              Checkbox(
                                value: allSelected,
                                onChanged: visible.isEmpty
                                    ? null
                                    : (_) => _toggleAll(),
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                              ),
                              Text(
                                'Select all',
                                style: AppTypography.inter(
                                  fontSize: AppTypography.bodySmallSize,
                                  fontWeight: FontWeight.w500,
                                  height: 1.4,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${widget.selectedIds.length} selected',
                                style: AppTypography.inter(
                                  fontSize: AppTypography.bodySmallSize,
                                  height: 1.4,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(color: listPanelCardBorder),
                              borderRadius: AppRadius.mdBorder,
                            ),
                            child: ClipRRect(
                              borderRadius: AppRadius.mdBorder,
                              child: visible.isEmpty
                                  ? Center(
                                      child: Text(
                                        widget.emptyMessage,
                                        style: InventoryStyles.emptyStateStyle,
                                      ),
                                    )
                                  : ListView.separated(
                                      itemCount: visible.length,
                                      separatorBuilder: (_, __) =>
                                          const Divider(
                                            height: 1,
                                            color: listPanelCardBorder,
                                          ),
                                      itemBuilder: (context, index) {
                                        final item = visible[index];
                                        final isSelected = widget.selectedIds
                                            .contains(item.id);
                                        return _BulkDialogItemRow(
                                          item: item,
                                          isSelected: isSelected,
                                          showQuantityBadge:
                                              widget.showQuantityBadge,
                                          onToggle: () => _toggleItem(item.id),
                                        );
                                      },
                                    ),
                            ),
                          ),
                        ),
                        if (widget.footer != null) ...[
                          const SizedBox(height: AppSpacing.md),
                          if (narrow)
                            Flexible(
                              child: SingleChildScrollView(
                                child: widget.footer,
                              ),
                            )
                          else
                            widget.footer!,
                        ],
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            OutlinedButton(
                              onPressed: widget.isSaving ? null : _dismiss,
                              child: Text(
                                widget.embedded ? 'Clear' : 'Cancel',
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            widget.isSaving
                                ? FilledButton(
                                    onPressed: null,
                                    child: const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  )
                                : FilledButton.icon(
                                    onPressed: widget.onPrimary,
                                    icon: Icon(primaryIcon, size: 18),
                                    label: Text(widget.primaryLabel),
                                  ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        if (widget.embedded) {
          return ClipRRect(
            borderRadius: AppRadius.lgBorder,
            child: surface,
          );
        }
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: ClipRRect(
            borderRadius: AppRadius.lgBorder,
            child: SizedBox(
              width: _dialogWidth,
              height: _dialogHeight,
              child: surface,
            ),
          ),
        );
      },
    );
  }
}
