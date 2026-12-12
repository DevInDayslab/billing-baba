import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/application/inventory_categories_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_search_provider.dart';
import 'package:billing_baba/features/inventory/inventory_constants.dart';
import 'package:billing_baba/features/inventory/models/bulk_item_row_draft.dart';
import 'package:billing_baba/features/inventory/models/category_model.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/mappers/category_mapper.dart';
import 'package:billing_baba/features/inventory/application/inventory_brands_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_units_provider.dart';
import 'package:billing_baba/features/inventory/application/item_settings_provider.dart';
import 'package:billing_baba/features/inventory/application/item_tier_prices_provider.dart';
import 'package:billing_baba/features/inventory/models/brand_model.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/bulk_update/bulk_update_column_filters.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/bulk_update/bulk_update_columns.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/bulk_update/bulk_update_grid.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/bulk_update/bulk_update_style.dart';
import 'package:billing_baba/features/pricing/models/price_tier.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_search_field.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

export 'package:billing_baba/features/inventory/presentation/desktop/widgets/bulk_update/bulk_update_columns.dart'
    show BulkUpdateItemsTab;

const _dialogMaxHeight = 860.0;
const _dialogMargin = 24.0;
TextStyle get _bulkUpdateTitleStyle => AppTypography.inter(
  fontSize: 20,
  fontWeight: FontWeight.w500,
  height: 1.25,
  color: AppColors.textPrimary,
);

/// Vyapar-style tabbed bulk update grid (dialog or embedded).
class BulkUpdateItemsGridPanel extends ConsumerStatefulWidget {
  const BulkUpdateItemsGridPanel({
    required this.itemType,
    this.embedded = false,
    super.key,
  });

  final ItemType itemType;
  final bool embedded;

  @override
  ConsumerState<BulkUpdateItemsGridPanel> createState() =>
      _BulkUpdateItemsGridPanelState();
}

class _BulkUpdateItemsGridPanelState
    extends ConsumerState<BulkUpdateItemsGridPanel> {
  BulkUpdateItemsTab _tab = BulkUpdateItemsTab.pricing;
  final _selectedIds = <String>{};
  final _drafts = <String, BulkItemRowDraft>{};

  /// Bumped per row whenever its draft is discarded so the text fields rebuild.
  final _generation = <String, int>{};
  var _searchQuery = '';
  var _isSaving = false;
  var _selectedOnly = false;
  var _modifiedOnly = false;
  String? _categoryFilter;

  /// Per-column header filters, keyed by [BulkUpdateColumn.key]. They are
  /// shared across tabs (e.g. the Item Name filter applies on every tab).
  final _columnFilters = <String, BulkColumnFilter>{};

  /// Every filterable column across all tabs, keyed by column key. Rebuilt
  /// with the item settings on each build.
  var _allColumns = <String, BulkUpdateColumn>{};
  var _wholesalePrices = <String, double>{};

  BulkItemRowDraft _draftFor(InventoryItem item) => BulkItemRowDraft.fromItem(
    item,
    wholesalePrice: _wholesalePrices[item.id],
  );

  bool _passesColumnFilters(InventoryItem item) {
    if (_columnFilters.isEmpty) return true;
    final live = _drafts[item.id]!;
    // Saved values are filtered on, so a row doesn't vanish while it is being
    // edited. Input-only columns (opening stock, location) use the live draft.
    BulkItemRowDraft? saved;
    for (final entry in _columnFilters.entries) {
      final column = _allColumns[entry.key];
      if (column == null) continue;
      final source = column.filterOnLiveValue
          ? live
          : (saved ??= _draftFor(item));
      if (!entry.value.matches(column.filterValue(source))) return false;
    }
    return true;
  }

  void _setColumnFilter(String key, BulkColumnFilter? filter) {
    setState(() {
      if (filter == null) {
        _columnFilters.remove(key);
      } else {
        _columnFilters[key] = filter;
      }
    });
  }

  List<InventoryItem> _eligibleItems(List<InventoryItem> all) {
    return all.where((item) => item.type == widget.itemType).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  void _ensureDrafts(List<InventoryItem> items) {
    for (final item in items) {
      _drafts.putIfAbsent(item.id, () => _draftFor(item));
    }
  }

  void _discardDraft(String id) {
    _drafts.remove(id);
    _generation[id] = (_generation[id] ?? 0) + 1;
  }

  void _clearAll() {
    for (final id in _drafts.keys.toList()) {
      _discardDraft(id);
    }
    _selectedIds.clear();
  }

  Iterable<BulkItemRowDraft> get _selectedDrafts =>
      _drafts.values.where((draft) => _selectedIds.contains(draft.itemId));

  int get _pricingUpdates => _selectedDrafts.fold(
    0,
    (sum, draft) => sum + draft.pricingChangeCount,
  );

  int get _stockUpdates =>
      _selectedDrafts.fold(0, (sum, draft) => sum + draft.stockChangeCount);

  int get _infoUpdates => _selectedDrafts.fold(
    0,
    (sum, draft) => sum + draft.itemInformationChangeCount,
  );

  bool get _canUpdate => _selectedDrafts.any((draft) => draft.hasAnyChanges);

  bool get _filtersActive =>
      _selectedOnly ||
      _modifiedOnly ||
      _categoryFilter != null ||
      _columnFilters.isNotEmpty;

  void _onFilterPicked(String value) {
    setState(() {
      switch (value) {
        case 'selected':
          _selectedOnly = !_selectedOnly;
        case 'modified':
          _modifiedOnly = !_modifiedOnly;
        case 'reset':
          _selectedOnly = false;
          _modifiedOnly = false;
          _categoryFilter = null;
          _columnFilters.clear();
        case 'cat:all':
          _categoryFilter = null;
        default:
          if (value.startsWith('cat:')) {
            _categoryFilter = value.substring(4);
          }
      }
    });
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _confirm(int count) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm update'),
        content: Text(
          'Update $count ${count == 1 ? 'item' : 'items'}? '
          'Only the cells you changed will be saved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Update Items'),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _apply() async {
    if (!_canUpdate || _isSaving) return;
    final drafts = _selectedDrafts.where((d) => d.hasAnyChanges).toList();
    if (drafts.isEmpty) return;

    for (final draft in drafts) {
      final problem = draft.validate();
      if (problem != null) {
        final name = draft.name.trim().isEmpty ? 'An item' : draft.name.trim();
        _showSnack('$name: $problem');
        return;
      }
    }

    if (!await _confirm(drafts.length) || !mounted) return;

    setState(() => _isSaving = true);
    final outcome = await ref
        .read(inventoryItemsProvider.notifier)
        .bulkUpdateItemRows(drafts: drafts);
    if (!mounted) return;
    setState(() {
      _isSaving = false;
      for (final id in outcome.updatedIds) {
        _discardDraft(id);
        _selectedIds.remove(id);
      }
    });

    final saved = outcome.updatedIds.length;
    if (outcome.failures.isEmpty) {
      if (!widget.embedded) Navigator.of(context).pop();
      _showSnack('Updated $saved item(s).');
      return;
    }
    final shown = outcome.failures.take(2).join(' | ');
    final more = outcome.failures.length > 2
        ? ' (+${outcome.failures.length - 2} more)'
        : '';
    _showSnack(
      saved > 0
          ? 'Updated $saved item(s). Failed ${outcome.failures.length}: $shown$more'
          : 'Update failed: $shown$more',
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories =
        ref.watch(inventoryCategoriesProvider).value ??
        const <InventoryCategory>[];
    final brands =
        ref.watch(inventoryBrandsProvider).value ?? const <BrandModel>[];
    final units =
        ref.watch(inventoryUnitsProvider).value ?? const <InventoryUnit>[];
    final settings =
        ref.watch(itemSettingsProvider).value ?? ItemSettings.defaults();
    // Drafts hold the saved wholesale price, so they wait for the tier prices:
    // a blank cell over an existing price would be misleading.
    final tierPrices = ref.watch(itemTierPricesProvider);
    final tiersReady = tierPrices.hasValue || tierPrices.hasError;
    _wholesalePrices = {
      for (final entry
          in (tierPrices.value ?? const <String, Map<String, double>>{})
              .entries)
        if (entry.value[PriceTier.wholesale] case final price?)
          entry.key: price,
    };
    final lookups = BulkUpdateLookups(
      settings: settings,
      itemType: widget.itemType,
      categories: categories,
      brands: brands,
      units: units,
      wholesaleAvailable: tierPrices.hasValue,
    );
    _allColumns = {
      for (final tab in BulkUpdateItemsTab.values)
        for (final column in bulkUpdateColumns(tab, lookups))
          column.key: column,
      bulkUpdateNameColumn.key: bulkUpdateNameColumn,
    };
    final columns = bulkUpdateColumns(_tab, lookups);
    final eligible = tiersReady
        ? _eligibleItems(ref.watch(inventoryItemListProvider))
        : const <InventoryItem>[];
    _ensureDrafts(eligible);

    final engine = ref.watch(inventorySearchEngineProvider);
    final visible =
        searchInventoryItems(
          engine,
          eligible,
          query: _searchQuery,
        ).where((item) {
          if (_selectedOnly && !_selectedIds.contains(item.id)) return false;
          if (_modifiedOnly && !(_drafts[item.id]?.hasAnyChanges ?? false)) {
            return false;
          }
          final filter = _categoryFilter;
          if (filter != null) {
            final categoryId = CategoryMapper.toApiCategoryId(item.categoryId);
            if (filter == uncategorizedCategoryId
                ? categoryId != null
                : categoryId != filter) {
              return false;
            }
          }
          return _passesColumnFilters(item);
        }).toList();

    final allSelected =
        visible.isNotEmpty &&
        visible.every((item) => _selectedIds.contains(item.id));

    final content = Material(
      color: AppColors.surface,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          widget.embedded ? AppSpacing.lg : 28,
          widget.embedded ? AppSpacing.md : 24,
          widget.embedded ? AppSpacing.lg : 28,
          20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _BulkUpdateHeader(
              embedded: widget.embedded,
              isSaving: _isSaving,
              onClose: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 20),
            _BulkUpdateTabBar(
              selected: _tab,
              onSelected: (tab) => setState(() => _tab = tab),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: InventorySearchField(
                    hint: 'Search items...',
                    initialValue: _searchQuery,
                    onChanged: (query) => setState(() => _searchQuery = query),
                  ),
                ),
                const SizedBox(width: 12),
                _BulkUpdateFilterButton(
                  active: _filtersActive,
                  selectedOnly: _selectedOnly,
                  modifiedOnly: _modifiedOnly,
                  categoryFilter: _categoryFilter,
                  categories: categories,
                  onPicked: _onFilterPicked,
                ),
              ],
            ),
            if (_columnFilters.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final entry in _columnFilters.entries)
                    if (_allColumns[entry.key] case final column?)
                      InputChip(
                        label: Text(
                          '${column.filterLabel}: '
                          '${entry.value.describe(column.filterOptions?.call(_drafts.values) ?? const [])}',
                          style: AppTypography.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.primary,
                          ),
                        ),
                        backgroundColor: AppColors.primary.withValues(
                          alpha: 0.07,
                        ),
                        side: BorderSide(
                          color: AppColors.primary.withValues(alpha: 0.2),
                        ),
                        visualDensity: VisualDensity.compact,
                        deleteIcon: const Icon(Icons.close, size: 14),
                        deleteIconColor: AppColors.primary,
                        onDeleted: () => _setColumnFilter(entry.key, null),
                      ),
                  TextButton(
                    onPressed: () => setState(_columnFilters.clear),
                    child: Text(
                      'Clear all',
                      style: AppTypography.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  border: Border.all(color: bulkUpdateBorder),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  // The grid stays mounted when nothing matches so its header
                  // filters remain reachable.
                  child: eligible.isEmpty
                      ? Center(
                          child: !tiersReady
                              ? const CircularProgressIndicator()
                              : Text(
                                  'No items available',
                                  style: InventoryStyles.emptyStateStyle
                                      .copyWith(fontWeight: FontWeight.w400),
                                ),
                        )
                      : columns.isEmpty
                      ? Center(
                          child: Text(
                            'Stock is not tracked for these items.',
                            style: InventoryStyles.emptyStateStyle.copyWith(
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        )
                      : BulkUpdateGrid(
                          key: ValueKey(_tab),
                          columns: columns,
                          items: visible,
                          columnFilters: _columnFilters,
                          onColumnFilterChanged: _setColumnFilter,
                          drafts: _drafts,
                          selectedIds: _selectedIds,
                          allSelected: allSelected,
                          rowKeyOf: (id) =>
                              '$id#${_generation[id] ?? 0}#${_tab.name}',
                          onToggleAll: () {
                            setState(() {
                              if (allSelected) {
                                for (final item in visible) {
                                  _selectedIds.remove(item.id);
                                }
                              } else {
                                _selectedIds.addAll(visible.map((i) => i.id));
                              }
                            });
                          },
                          onToggleItem: (id) => setState(() {
                            if (!_selectedIds.add(id)) {
                              _selectedIds.remove(id);
                            }
                          }),
                          onDraftChanged: (id) => setState(() {
                            // Editing a row selects it so it is actually saved.
                            _selectedIds.add(id);
                          }),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Divider(height: 1, color: bulkUpdateBorder),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: _BulkUpdateStatsBar(
                    pricingUpdates: _pricingUpdates,
                    stockUpdates: _stockUpdates,
                    infoUpdates: _infoUpdates,
                  ),
                ),
                const SizedBox(width: 16),
                OutlinedButton(
                  onPressed: _isSaving
                      ? null
                      : () {
                          if (widget.embedded) {
                            setState(_clearAll);
                          } else {
                            Navigator.of(context).pop();
                          }
                        },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    side: BorderSide(
                      color: AppColors.primary.withValues(alpha: 0.35),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: Text(
                    widget.embedded ? 'Clear' : 'Cancel',
                    style: AppTypography.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  onPressed: _isSaving || !_canUpdate ? null : _apply,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    disabledBackgroundColor: AppColors.primary.withValues(
                      alpha: 0.35,
                    ),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: _isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(LucideIcons.refreshCw, size: 16),
                  label: Text(
                    'Update Items',
                    style: AppTypography.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (widget.embedded) {
      return content;
    }

    final media = MediaQuery.sizeOf(context);
    final width = media.width - _dialogMargin * 2;
    final height = (media.height - _dialogMargin * 2).clamp(
      560.0,
      _dialogMaxHeight,
    );

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(_dialogMargin),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 32,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(width: width, height: height, child: content),
        ),
      ),
    );
  }
}

class _BulkUpdateHeader extends StatelessWidget {
  const _BulkUpdateHeader({
    required this.embedded,
    required this.isSaving,
    required this.onClose,
  });

  final bool embedded;
  final bool isSaving;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text('Bulk Update Items', style: _bulkUpdateTitleStyle),
        ),
        if (!embedded)
          Material(
            color: bulkUpdateHeaderBg,
            shape: const CircleBorder(),
            child: IconButton(
              onPressed: isSaving ? null : onClose,
              icon: Icon(
                Icons.close,
                size: 18,
                color: AppColors.textSecondary.withValues(alpha: 0.9),
              ),
              tooltip: 'Close',
              visualDensity: VisualDensity.compact,
            ),
          ),
      ],
    );
  }
}

class _BulkUpdateFilterButton extends StatelessWidget {
  const _BulkUpdateFilterButton({
    required this.active,
    required this.selectedOnly,
    required this.modifiedOnly,
    required this.categoryFilter,
    required this.categories,
    required this.onPicked,
  });

  final bool active;
  final bool selectedOnly;
  final bool modifiedOnly;
  final String? categoryFilter;
  final List<InventoryCategory> categories;
  final ValueChanged<String> onPicked;

  @override
  Widget build(BuildContext context) {
    final sorted = categories.where((c) => !c.isUncategorized).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return PopupMenuButton<String>(
      tooltip: 'Filter',
      onSelected: onPicked,
      itemBuilder: (context) => [
        CheckedPopupMenuItem(
          value: 'selected',
          checked: selectedOnly,
          child: const Text('Selected rows only'),
        ),
        CheckedPopupMenuItem(
          value: 'modified',
          checked: modifiedOnly,
          child: const Text('Modified rows only'),
        ),
        const PopupMenuDivider(),
        CheckedPopupMenuItem(
          value: 'cat:all',
          checked: categoryFilter == null,
          child: const Text('All categories'),
        ),
        CheckedPopupMenuItem(
          value: 'cat:$uncategorizedCategoryId',
          checked: categoryFilter == uncategorizedCategoryId,
          child: const Text('Uncategorized'),
        ),
        for (final category in sorted)
          CheckedPopupMenuItem(
            value: 'cat:${category.id}',
            checked: categoryFilter == category.id,
            child: Text(category.name),
          ),
        if (active) ...[
          const PopupMenuDivider(),
          const PopupMenuItem(value: 'reset', child: Text('Reset filters')),
        ],
      ],
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: active
              ? AppColors.primary.withValues(alpha: 0.08)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active ? AppColors.primary : bulkUpdateBorder,
          ),
        ),
        child: Icon(
          LucideIcons.listFilter,
          size: 18,
          color: active ? AppColors.primary : AppColors.textSecondary,
        ),
      ),
    );
  }
}

class _BulkUpdateTabBar extends StatelessWidget {
  const _BulkUpdateTabBar({
    required this.selected,
    required this.onSelected,
  });

  final BulkUpdateItemsTab selected;
  final ValueChanged<BulkUpdateItemsTab> onSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _tabChip('Pricing', BulkUpdateItemsTab.pricing),
        _tabChip('Stock', BulkUpdateItemsTab.stock),
        _tabChip('Item Information', BulkUpdateItemsTab.itemInformation),
      ],
    );
  }

  Widget _tabChip(String label, BulkUpdateItemsTab tab) {
    final isSelected = selected == tab;
    return Padding(
      padding: const EdgeInsets.only(right: 28),
      child: InkWell(
        onTap: () => onSelected(tab),
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: isSelected ? AppColors.primary : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            label,
            style: AppTypography.inter(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: isSelected ? AppColors.primary : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _BulkUpdateStatsBar extends StatelessWidget {
  const _BulkUpdateStatsBar({
    required this.pricingUpdates,
    required this.stockUpdates,
    required this.infoUpdates,
  });

  final int pricingUpdates;
  final int stockUpdates;
  final int infoUpdates;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.12)),
      ),
      child: Row(
        children: [
          Icon(
            LucideIcons.refreshCw,
            size: 14,
            color: AppColors.primary.withValues(alpha: 0.85),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Pricing - $pricingUpdates Updates, Stock - $stockUpdates Updates, '
              'Item Information - $infoUpdates Updates',
              style: AppTypography.inter(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
