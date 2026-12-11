import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/application/inventory_categories_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_search_provider.dart';
import 'package:billing_baba/features/inventory/inventory_constants.dart';
import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/bulk_item_row_draft.dart';
import 'package:billing_baba/features/inventory/models/category_model.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/mappers/category_mapper.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_search_field.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

enum BulkUpdateItemsTab { pricing, stock, itemInformation }

const _dialogMaxHeight = 860.0;
const _dialogMargin = 24.0;
const _rowHeight = 48.0;
const _headerHeight = 40.0;
const _indexColumnWidth = 36.0;
const _checkboxColumnWidth = 40.0;
const _cellHorizontalPadding = 6.0;
const _bulkUpdateBorder = Color(0xFFE7E9F0);
const _bulkUpdateHeaderBg = Color(0xFFF9FAFB);
const _bulkUpdateFieldFill = Color(0xFFFCFCFD);
const _bulkUpdateSelectedRow = Color(0xFFF4F0FF);
const _bulkUpdateRowStripe = Color(0xFFFAFAFC);

TextStyle get _bulkUpdateTitleStyle => AppTypography.inter(
  fontSize: 20,
  fontWeight: FontWeight.w500,
  height: 1.25,
  color: AppColors.textPrimary,
);

TextStyle get _bulkUpdateHeaderLabelStyle => AppTypography.inter(
  fontSize: 11,
  fontWeight: FontWeight.w500,
  letterSpacing: 0.45,
  color: AppColors.textSecondary,
);

TextStyle get _bulkUpdateFieldTextStyle => AppTypography.inter(
  fontSize: 13,
  fontWeight: FontWeight.w400,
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

  /// Per-column header filters, keyed by [_BulkUpdateColumn.key]. They are
  /// shared across tabs (e.g. the Item Name filter applies on every tab).
  final _columnFilters = <String, _ColumnFilter>{};

  /// Every filterable column across all tabs, keyed by column key.
  static final Map<String, _BulkUpdateColumn> _allColumns = {
    for (final tab in BulkUpdateItemsTab.values)
      for (final column in _BulkUpdateGrid.columnsForTab(tab, true))
        column.key: column,
  };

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
          : (saved ??= BulkItemRowDraft.fromItem(item));
      if (!entry.value.matches(column.filterValue(source))) return false;
    }
    return true;
  }

  void _setColumnFilter(String key, _ColumnFilter? filter) {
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
      _drafts.putIfAbsent(item.id, () => BulkItemRowDraft.fromItem(item));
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
    final eligible = _eligibleItems(ref.watch(inventoryItemListProvider));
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
                          '${entry.value.describe(column.filterOptions?.call(categories, _drafts.values) ?? const [])}',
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
                  border: Border.all(color: _bulkUpdateBorder),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  // The grid stays mounted when nothing matches so its header
                  // filters remain reachable.
                  child: eligible.isEmpty
                      ? Center(
                          child: Text(
                            'No items available',
                            style: InventoryStyles.emptyStateStyle.copyWith(
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        )
                      : _BulkUpdateGrid(
                          tab: _tab,
                          items: visible,
                          columnFilters: _columnFilters,
                          onColumnFilterChanged: _setColumnFilter,
                          drafts: _drafts,
                          categories: categories,
                          selectedIds: _selectedIds,
                          allSelected: allSelected,
                          showStockColumns: widget.itemType == ItemType.product,
                          generationOf: (id) => _generation[id] ?? 0,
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
            const Divider(height: 1, color: _bulkUpdateBorder),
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
            color: _bulkUpdateHeaderBg,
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
            color: active ? AppColors.primary : _bulkUpdateBorder,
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

class _BulkUpdateGrid extends StatelessWidget {
  const _BulkUpdateGrid({
    required this.tab,
    required this.items,
    required this.columnFilters,
    required this.onColumnFilterChanged,
    required this.drafts,
    required this.categories,
    required this.selectedIds,
    required this.allSelected,
    required this.showStockColumns,
    required this.generationOf,
    required this.onToggleAll,
    required this.onToggleItem,
    required this.onDraftChanged,
  });

  final BulkUpdateItemsTab tab;
  final List<InventoryItem> items;
  final Map<String, _ColumnFilter> columnFilters;
  final void Function(String key, _ColumnFilter? filter) onColumnFilterChanged;
  final Map<String, BulkItemRowDraft> drafts;
  final List<InventoryCategory> categories;
  final Set<String> selectedIds;
  final bool allSelected;
  final bool showStockColumns;
  final int Function(String id) generationOf;
  final VoidCallback onToggleAll;
  final ValueChanged<String> onToggleItem;
  final ValueChanged<String> onDraftChanged;

  static const _minGridWidth = 1100.0;

  @override
  Widget build(BuildContext context) {
    if (tab == BulkUpdateItemsTab.stock && !showStockColumns) {
      return Center(
        child: Text(
          'Services do not track stock.',
          style: InventoryStyles.emptyStateStyle.copyWith(
            fontWeight: FontWeight.w400,
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= _minGridWidth) {
          return _buildGrid(context);
        }
        // Narrow screens (mobile): scroll the wide grid sideways.
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: _minGridWidth,
            height: constraints.maxHeight,
            child: _buildGrid(context),
          ),
        );
      },
    );
  }

  Widget _buildGrid(BuildContext context) {
    final columns = columnsForTab(tab, showStockColumns);
    return Column(
      children: [
        SizedBox(
          height: _headerHeight,
          child: ColoredBox(
            color: _bulkUpdateHeaderBg,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _BulkUpdateLeadingCell(
                  width: _checkboxColumnWidth,
                  child: Checkbox(
                    value: allSelected,
                    onChanged: (_) => onToggleAll(),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    activeColor: AppColors.primary,
                  ),
                ),
                _BulkUpdateLeadingCell(
                  width: _indexColumnWidth,
                  child: Text('#', style: _bulkUpdateHeaderLabelStyle),
                ),
                for (final column in columns)
                  _BulkUpdateFlexCell(
                    flex: column.flex,
                    verticalPadding: 0,
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            column.label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: _bulkUpdateHeaderLabelStyle,
                          ),
                        ),
                        const SizedBox(width: 2),
                        _ColumnFilterButton(
                          column: column,
                          current: columnFilters[column.key],
                          options:
                              column.filterOptions?.call(
                                categories,
                                drafts.values,
                              ) ??
                              const [],
                          onChanged: (filter) =>
                              onColumnFilterChanged(column.key, filter),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const Divider(height: 1, color: _bulkUpdateBorder),
        if (items.isEmpty)
          Expanded(
            child: Center(
              child: Text(
                'No matching items',
                style: InventoryStyles.emptyStateStyle.copyWith(
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
          )
        else
          Expanded(
            child: ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: _bulkUpdateBorder),
              itemBuilder: (context, index) {
                final item = items[index];
                final draft = drafts[item.id]!;
                final isSelected = selectedIds.contains(item.id);
                final rowColor = isSelected
                    ? _bulkUpdateSelectedRow
                    : (index.isOdd ? _bulkUpdateRowStripe : AppColors.surface);
                final onChanged = () => onDraftChanged(item.id);
                return ColoredBox(
                  key: ValueKey(
                    '${item.id}#${generationOf(item.id)}#${tab.name}',
                  ),
                  color: rowColor,
                  child: SizedBox(
                    height: _rowHeight,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _BulkUpdateLeadingCell(
                          width: _checkboxColumnWidth,
                          child: Center(
                            child: Checkbox(
                              value: isSelected,
                              onChanged: (_) => onToggleItem(item.id),
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              activeColor: AppColors.primary,
                            ),
                          ),
                        ),
                        _BulkUpdateLeadingCell(
                          width: _indexColumnWidth,
                          child: Center(
                            child: Text(
                              '${index + 1}',
                              style: _bulkUpdateFieldTextStyle.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                        for (final column in columns)
                          _BulkUpdateFlexCell(
                            flex: column.flex,
                            child: column.build(
                              context,
                              draft,
                              categories,
                              onChanged,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  static List<_BulkUpdateColumn> columnsForTab(
    BulkUpdateItemsTab tab,
    bool showStock,
  ) {
    return switch (tab) {
      BulkUpdateItemsTab.pricing => [
        _nameColumn(),
        _categoryColumn(),
        _hsnColumn(),
        _BulkUpdateColumn(
          key: 'purchasePrice',
          label: 'PURCHASE',
          flex: 3,
          filterKind: _FilterKind.number,
          filterValue: (draft) => draft.purchasePrice,
          build: (context, draft, categories, onChanged) => _moneyField(
            draft.purchasePrice,
            (v) {
              draft.purchasePrice = v;
              onChanged();
            },
          ),
        ),
        _BulkUpdateColumn(
          key: 'purchaseTaxMode',
          label: 'PURCH. TAX',
          flex: 3,
          filterKind: _FilterKind.options,
          filterValue: (draft) => draft.purchaseTaxMode.name,
          filterOptions: _taxModeOptions,
          build: (context, draft, categories, onChanged) =>
              _taxModeDropdown(draft.purchaseTaxMode, (mode) {
                draft.purchaseTaxMode = mode;
                onChanged();
              }),
        ),
        _BulkUpdateColumn(
          key: 'salePrice',
          label: 'SALE PRICE',
          flex: 3,
          filterKind: _FilterKind.number,
          filterValue: (draft) => draft.salePrice,
          build: (context, draft, categories, onChanged) => _moneyField(
            draft.salePrice,
            (v) {
              draft.salePrice = v;
              onChanged();
            },
          ),
        ),
        _BulkUpdateColumn(
          key: 'mrp',
          label: 'MRP',
          flex: 2,
          filterKind: _FilterKind.number,
          filterValue: (draft) => draft.mrp,
          build: (context, draft, categories, onChanged) => _moneyField(
            draft.mrp,
            (v) {
              draft.mrp = v;
              onChanged();
            },
          ),
        ),
        _BulkUpdateColumn(
          key: 'saleTaxMode',
          label: 'SALE TAX',
          flex: 3,
          filterKind: _FilterKind.options,
          filterValue: (draft) => draft.saleTaxMode.name,
          filterOptions: _taxModeOptions,
          build: (context, draft, categories, onChanged) =>
              _taxModeDropdown(draft.saleTaxMode, (mode) {
                draft.saleTaxMode = mode;
                onChanged();
              }),
        ),
        _BulkUpdateColumn(
          key: 'taxRate',
          label: 'TAX RATE',
          flex: 3,
          filterKind: _FilterKind.options,
          filterValue: (draft) => draft.taxRate.trim(),
          filterOptions: _taxRateOptions,
          build: (context, draft, categories, onChanged) =>
              _taxRateDropdown(draft, onChanged),
        ),
      ],
      BulkUpdateItemsTab.stock when showStock => [
        _nameColumn(),
        _BulkUpdateColumn(
          key: 'openingQuantity',
          label: 'OPENING QTY',
          flex: 3,
          filterKind: _FilterKind.number,
          filterValue: (draft) => draft.openingQuantity,
          filterOnLiveValue: true,
          build: (context, draft, categories, onChanged) =>
              _textField(draft.openingQuantity, (v) {
                draft.openingQuantity = v;
                draft.markOpeningTouched();
                onChanged();
              }, numeric: true),
        ),
        _BulkUpdateColumn(
          key: 'atPrice',
          label: 'AT PRICE',
          flex: 3,
          filterKind: _FilterKind.number,
          filterValue: (draft) => draft.atPrice,
          filterOnLiveValue: true,
          build: (context, draft, categories, onChanged) => _moneyField(
            draft.atPrice,
            (v) {
              draft.atPrice = v;
              draft.markOpeningTouched();
              onChanged();
            },
          ),
        ),
        _BulkUpdateColumn(
          key: 'asOfDate',
          label: 'AS OF DATE',
          flex: 3,
          filterKind: _FilterKind.date,
          filterValue: (draft) => draft.asOfDate,
          filterOnLiveValue: true,
          build: (context, draft, categories, onChanged) =>
              _dateField(context, draft, onChanged),
        ),
        _BulkUpdateColumn(
          key: 'currentQuantity',
          label: 'CURRENT QTY',
          flex: 3,
          filterKind: _FilterKind.number,
          filterValue: (draft) => draft.currentQuantity,
          build: (context, draft, categories, onChanged) => Text(
            draft.currentQuantity,
            style: _bulkUpdateFieldTextStyle,
          ),
        ),
        _BulkUpdateColumn(
          key: 'minStock',
          label: 'MIN STOCK',
          flex: 3,
          filterKind: _FilterKind.number,
          filterValue: (draft) => draft.minStock,
          build: (context, draft, categories, onChanged) =>
              _textField(draft.minStock, (v) {
                draft.minStock = v;
                onChanged();
              }, numeric: true),
        ),
        _BulkUpdateColumn(
          key: 'location',
          label: 'LOCATION',
          flex: 4,
          filterKind: _FilterKind.text,
          filterValue: (draft) => draft.location,
          filterOnLiveValue: true,
          build: (context, draft, categories, onChanged) =>
              _textField(draft.location, (v) {
                draft.location = v;
                draft.markLocationTouched();
                onChanged();
              }),
        ),
      ],
      BulkUpdateItemsTab.stock => const [],
      BulkUpdateItemsTab.itemInformation => [
        _nameColumn(),
        _categoryColumn(),
        _hsnColumn(),
        _BulkUpdateColumn(
          key: 'itemCode',
          label: 'ITEM CODE',
          flex: 3,
          filterKind: _FilterKind.text,
          filterValue: (draft) => draft.itemCode,
          build: (context, draft, categories, onChanged) =>
              _textField(draft.itemCode, (v) {
                draft.itemCode = v;
                onChanged();
              }),
        ),
      ],
    };
  }

  static _BulkUpdateColumn _nameColumn() => _BulkUpdateColumn(
    key: 'name',
    label: 'ITEM NAME *',
    flex: 5,
    filterKind: _FilterKind.text,
    filterValue: (draft) => draft.name,
    build: (context, draft, categories, onChanged) =>
        _textField(draft.name, (v) {
          draft.name = v;
          onChanged();
        }),
  );

  static _BulkUpdateColumn _categoryColumn() => _BulkUpdateColumn(
    key: 'category',
    label: 'CATEGORY',
    flex: 4,
    filterKind: _FilterKind.options,
    filterValue: (draft) => draft.categoryId ?? uncategorizedCategoryId,
    filterOptions: (categories, drafts) => [
      for (final category in _categoryChoices(categories))
        _FilterOption(category.id, category.name),
    ],
    build: (context, draft, categories, onChanged) =>
        _categoryDropdown(draft, categories, onChanged),
  );

  static _BulkUpdateColumn _hsnColumn() => _BulkUpdateColumn(
    key: 'hsnCode',
    label: 'ITEM HSN',
    flex: 3,
    filterKind: _FilterKind.text,
    filterValue: (draft) => draft.hsnCode,
    build: (context, draft, categories, onChanged) =>
        _textField(draft.hsnCode, (v) {
          draft.hsnCode = v;
          onChanged();
        }),
  );

  static List<_FilterOption> _taxModeOptions(
    List<InventoryCategory> categories,
    Iterable<BulkItemRowDraft> drafts,
  ) => [
    _FilterOption(PriceTaxMode.withoutTax.name, 'Excluded'),
    _FilterOption(PriceTaxMode.withTax.name, 'Included'),
  ];

  static List<_FilterOption> _taxRateOptions(
    List<InventoryCategory> categories,
    Iterable<BulkItemRowDraft> drafts,
  ) {
    final rates =
        {
          '',
          '0',
          '5',
          '12',
          '18',
          '28',
          for (final draft in drafts) draft.taxRate.trim(),
        }.toList()..sort((a, b) {
          if (a.isEmpty || b.isEmpty) return a.isEmpty ? -1 : 1;
          return (double.tryParse(a) ?? 0).compareTo(double.tryParse(b) ?? 0);
        });
    return [
      for (final rate in rates)
        _FilterOption(rate, rate.isEmpty ? 'None' : '$rate%'),
    ];
  }

  /// Categories offered in the dropdown and the category filter, deduplicated
  /// and sorted, always including Uncategorized.
  static List<InventoryCategory> _categoryChoices(
    List<InventoryCategory> categories,
  ) {
    final unique = <String, InventoryCategory>{};
    for (final category in categories) {
      unique.putIfAbsent(category.id, () => category);
    }
    unique.putIfAbsent(
      uncategorizedCategoryId,
      () => InventoryCategory(
        id: uncategorizedCategoryId,
        name: 'Uncategorized',
        isUncategorized: true,
      ),
    );
    return unique.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  static Widget _textField(
    String value,
    ValueChanged<String> onChanged, {
    bool numeric = false,
  }) {
    return TextFormField(
      initialValue: value,
      style: _bulkUpdateFieldTextStyle,
      decoration: _inputDecoration(),
      keyboardType: numeric
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      inputFormatters: numeric
          ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))]
          : null,
      onChanged: onChanged,
    );
  }

  static Widget _moneyField(String value, ValueChanged<String> onChanged) {
    return TextFormField(
      initialValue: value,
      style: _bulkUpdateFieldTextStyle,
      decoration: _inputDecoration(
        prefixWidget: Text(
          '₹',
          style: _bulkUpdateFieldTextStyle.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
      ],
      onChanged: onChanged,
    );
  }

  static InputDecoration _inputDecoration({Widget? prefixWidget}) {
    return InputDecoration(
      isDense: true,
      filled: true,
      fillColor: _bulkUpdateFieldFill,
      prefixIcon: prefixWidget == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(left: 8, right: 2),
              child: prefixWidget,
            ),
      prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _bulkUpdateBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(
          color: AppColors.primary.withValues(alpha: 0.45),
        ),
      ),
    );
  }

  static Widget _categoryDropdown(
    BulkItemRowDraft draft,
    List<InventoryCategory> categories,
    VoidCallback onChanged,
  ) {
    final items = _categoryChoices(categories);

    final selectedId = draft.categoryId ?? uncategorizedCategoryId;
    // Keep a category that is no longer in the list so the value stays valid.
    if (!items.any((category) => category.id == selectedId)) {
      items.add(
        InventoryCategory(id: selectedId, name: 'Unknown category'),
      );
    }

    return DropdownButtonFormField<String>(
      value: selectedId,
      isExpanded: true,
      isDense: true,
      style: _bulkUpdateFieldTextStyle,
      decoration: _inputDecoration(),
      items: [
        for (final category in items)
          DropdownMenuItem(value: category.id, child: Text(category.name)),
      ],
      onChanged: (value) {
        draft.categoryId = CategoryMapper.toApiCategoryId(value);
        onChanged();
      },
    );
  }

  static Widget _taxModeDropdown(
    PriceTaxMode value,
    ValueChanged<PriceTaxMode> onChanged,
  ) {
    return DropdownButtonFormField<PriceTaxMode>(
      value: value,
      isExpanded: true,
      isDense: true,
      style: _bulkUpdateFieldTextStyle,
      decoration: _inputDecoration(),
      items: const [
        DropdownMenuItem(
          value: PriceTaxMode.withoutTax,
          child: Text('Excluded'),
        ),
        DropdownMenuItem(
          value: PriceTaxMode.withTax,
          child: Text('Included'),
        ),
      ],
      onChanged: (mode) {
        if (mode != null) onChanged(mode);
      },
    );
  }

  static Widget _taxRateDropdown(
    BulkItemRowDraft draft,
    VoidCallback onChanged,
  ) {
    final selected = draft.taxRate.trim();
    final rates = ['', '0', '5', '12', '18', '28'];
    // Keep an existing non-standard rate (e.g. 3 or 0.25) selectable.
    if (!rates.contains(selected)) rates.add(selected);
    return DropdownButtonFormField<String>(
      value: selected,
      isExpanded: true,
      isDense: true,
      style: _bulkUpdateFieldTextStyle,
      decoration: _inputDecoration(),
      items: [
        for (final rate in rates)
          DropdownMenuItem(
            value: rate,
            child: Text(rate.isEmpty ? 'None' : '$rate%'),
          ),
      ],
      onChanged: (value) {
        draft.taxRate = value ?? '';
        onChanged();
      },
    );
  }

  static Widget _dateField(
    BuildContext context,
    BulkItemRowDraft draft,
    VoidCallback onChanged,
  ) {
    final date = draft.asOfDate ?? DateTime.now();
    final label =
        '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
    return InkWell(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: date,
          firstDate: DateTime(2000),
          lastDate: DateTime(2100),
        );
        if (picked != null) {
          draft.asOfDate = picked;
          draft.markOpeningTouched();
          onChanged();
        }
      },
      child: InputDecorator(
        decoration: _inputDecoration(),
        child: Text(label, style: _bulkUpdateFieldTextStyle),
      ),
    );
  }
}

class _BulkUpdateColumn {
  const _BulkUpdateColumn({
    required this.key,
    required this.label,
    required this.flex,
    required this.build,
    required this.filterKind,
    required this.filterValue,
    this.filterOnLiveValue = false,
    this.filterOptions,
  });

  /// Stable id shared by the same column on different tabs.
  final String key;
  final String label;
  final int flex;
  final Widget Function(
    BuildContext context,
    BulkItemRowDraft draft,
    List<InventoryCategory> categories,
    VoidCallback onChanged,
  )
  build;

  final _FilterKind filterKind;

  /// The value a filter is matched against: a `String`, or a `DateTime` for
  /// [_FilterKind.date]. Options filters match on the option value.
  final Object? Function(BulkItemRowDraft draft) filterValue;

  /// Filter on the edited (unsaved) value instead of the saved one. Used for
  /// input-only columns that have no saved value.
  final bool filterOnLiveValue;

  final List<_FilterOption> Function(
    List<InventoryCategory> categories,
    Iterable<BulkItemRowDraft> drafts,
  )?
  filterOptions;

  /// "ITEM NAME *" -> "Item Name".
  String get filterLabel => label
      .replaceAll('*', '')
      .trim()
      .split(' ')
      .map(
        (word) => word.isEmpty
            ? word
            : word[0].toUpperCase() + word.substring(1).toLowerCase(),
      )
      .join(' ');
}

enum _FilterKind { text, number, options, date }

class _FilterOption {
  const _FilterOption(this.value, this.label);

  final String value;
  final String label;
}

String _formatFilterDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/'
    '${date.year}';

String _formatFilterNumber(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toString();

sealed class _ColumnFilter {
  const _ColumnFilter();

  bool matches(Object? value);

  String describe(List<_FilterOption> options);
}

final class _TextFilter extends _ColumnFilter {
  const _TextFilter(this.query);

  final String query;

  @override
  bool matches(Object? value) => (value as String? ?? '')
      .toLowerCase()
      .contains(query.trim().toLowerCase());

  @override
  String describe(List<_FilterOption> options) => '"${query.trim()}"';
}

final class _NumberFilter extends _ColumnFilter {
  const _NumberFilter({this.min, this.max});

  final double? min;
  final double? max;

  @override
  bool matches(Object? value) {
    final number = double.tryParse((value as String? ?? '').trim());
    if (number == null) return false;
    if (min != null && number < min!) return false;
    if (max != null && number > max!) return false;
    return true;
  }

  @override
  String describe(List<_FilterOption> options) {
    final lo = min;
    final hi = max;
    if (lo != null && hi != null) {
      return '${_formatFilterNumber(lo)} – ${_formatFilterNumber(hi)}';
    }
    if (lo != null) return '≥ ${_formatFilterNumber(lo)}';
    return '≤ ${_formatFilterNumber(hi!)}';
  }
}

final class _OptionsFilter extends _ColumnFilter {
  const _OptionsFilter(this.values);

  final Set<String> values;

  @override
  bool matches(Object? value) => values.contains(value);

  @override
  String describe(List<_FilterOption> options) {
    final labels = [
      for (final option in options)
        if (values.contains(option.value)) option.label,
    ];
    if (labels.isEmpty) return '${values.length} selected';
    if (labels.length <= 2) return labels.join(', ');
    return '${labels.length} selected';
  }
}

final class _DateFilter extends _ColumnFilter {
  const _DateFilter({this.from, this.to});

  final DateTime? from;
  final DateTime? to;

  @override
  bool matches(Object? value) {
    if (value is! DateTime) return false;
    final day = DateUtils.dateOnly(value);
    if (from != null && day.isBefore(DateUtils.dateOnly(from!))) return false;
    if (to != null && day.isAfter(DateUtils.dateOnly(to!))) return false;
    return true;
  }

  @override
  String describe(List<_FilterOption> options) {
    final start = from;
    final end = to;
    if (start != null && end != null) {
      return '${_formatFilterDate(start)} – ${_formatFilterDate(end)}';
    }
    if (start != null) return 'from ${_formatFilterDate(start)}';
    return 'until ${_formatFilterDate(end!)}';
  }
}

/// What the filter popup returns: `filter == null` clears the column's filter.
/// A dismissed popup returns nothing and leaves the filter unchanged.
class _FilterMenuResult {
  const _FilterMenuResult(this.filter);

  final _ColumnFilter? filter;
}

/// Small funnel icon in a column header that opens that column's filter.
class _ColumnFilterButton extends StatelessWidget {
  const _ColumnFilterButton({
    required this.column,
    required this.current,
    required this.options,
    required this.onChanged,
  });

  final _BulkUpdateColumn column;
  final _ColumnFilter? current;
  final List<_FilterOption> options;
  final ValueChanged<_ColumnFilter?> onChanged;

  @override
  Widget build(BuildContext context) {
    final active = current != null;
    return PopupMenuButton<_FilterMenuResult>(
      tooltip: 'Filter ${column.filterLabel}',
      padding: EdgeInsets.zero,
      position: PopupMenuPosition.under,
      constraints: const BoxConstraints(minWidth: 260, maxWidth: 300),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: AppColors.surface,
      onSelected: (result) => onChanged(result.filter),
      itemBuilder: (context) => [
        _FilterMenuEntry(
          child: _ColumnFilterEditor(
            column: column,
            initial: current,
            options: options,
          ),
        ),
      ],
      child: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: active
              ? AppColors.primary.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(
          LucideIcons.listFilter,
          size: 13,
          color: active
              ? AppColors.primary
              : AppColors.textSecondary.withValues(alpha: 0.7),
        ),
      ),
    );
  }
}

/// Hosts an arbitrary widget (the filter form) inside a popup menu route.
class _FilterMenuEntry extends PopupMenuEntry<_FilterMenuResult> {
  const _FilterMenuEntry({required this.child});

  final Widget child;

  @override
  double get height => 0;

  @override
  bool represents(_FilterMenuResult? value) => false;

  @override
  State<_FilterMenuEntry> createState() => _FilterMenuEntryState();
}

class _FilterMenuEntryState extends State<_FilterMenuEntry> {
  @override
  Widget build(BuildContext context) => widget.child;
}

class _ColumnFilterEditor extends StatefulWidget {
  const _ColumnFilterEditor({
    required this.column,
    required this.initial,
    required this.options,
  });

  final _BulkUpdateColumn column;
  final _ColumnFilter? initial;
  final List<_FilterOption> options;

  @override
  State<_ColumnFilterEditor> createState() => _ColumnFilterEditorState();
}

class _ColumnFilterEditorState extends State<_ColumnFilterEditor> {
  late final TextEditingController _text;
  late final TextEditingController _min;
  late final TextEditingController _max;
  late Set<String> _selected;
  DateTime? _from;
  DateTime? _to;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _text = TextEditingController(
      text: initial is _TextFilter ? initial.query : '',
    );
    _min = TextEditingController(
      text: initial is _NumberFilter && initial.min != null
          ? _formatFilterNumber(initial.min!)
          : '',
    );
    _max = TextEditingController(
      text: initial is _NumberFilter && initial.max != null
          ? _formatFilterNumber(initial.max!)
          : '',
    );
    _selected = initial is _OptionsFilter
        ? {...initial.values}
        : {for (final option in widget.options) option.value};
    if (initial is _DateFilter) {
      _from = initial.from;
      _to = initial.to;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  /// The filter the form describes, or `null` when it filters nothing out.
  _ColumnFilter? _build() {
    switch (widget.column.filterKind) {
      case _FilterKind.text:
        final query = _text.text.trim();
        return query.isEmpty ? null : _TextFilter(query);
      case _FilterKind.number:
        var min = double.tryParse(_min.text.trim());
        var max = double.tryParse(_max.text.trim());
        if (min == null && max == null) return null;
        if (min != null && max != null && min > max) {
          (min, max) = (max, min);
        }
        return _NumberFilter(min: min, max: max);
      case _FilterKind.options:
        final all = widget.options.every((o) => _selected.contains(o.value));
        return all ? null : _OptionsFilter({..._selected});
      case _FilterKind.date:
        var from = _from;
        var to = _to;
        if (from == null && to == null) return null;
        if (from != null && to != null && from.isAfter(to)) {
          (from, to) = (to, from);
        }
        return _DateFilter(from: from, to: to);
    }
  }

  bool get _canApply =>
      widget.column.filterKind != _FilterKind.options || _selected.isNotEmpty;

  void _apply() {
    if (!_canApply) return;
    Navigator.of(context).pop(_FilterMenuResult(_build()));
  }

  void _clear() => Navigator.of(context).pop(const _FilterMenuResult(null));

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Filter by ${widget.column.filterLabel}',
            style: AppTypography.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          _body(context),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: widget.initial == null ? null : _clear,
                child: const Text('Clear'),
              ),
              const SizedBox(width: 6),
              FilledButton(
                onPressed: _canApply ? _apply : null,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text('Apply'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context) {
    switch (widget.column.filterKind) {
      case _FilterKind.text:
        return TextField(
          controller: _text,
          autofocus: true,
          style: _bulkUpdateFieldTextStyle,
          decoration: _BulkUpdateGrid._inputDecoration().copyWith(
            hintText: 'Contains...',
          ),
          onSubmitted: (_) => _apply(),
        );
      case _FilterKind.number:
        Widget field(TextEditingController controller, String hint) => Expanded(
          child: TextField(
            controller: controller,
            style: _bulkUpdateFieldTextStyle,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
            ),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            decoration: _BulkUpdateGrid._inputDecoration().copyWith(
              hintText: hint,
            ),
            onSubmitted: (_) => _apply(),
          ),
        );
        return Row(
          children: [
            field(_min, 'Min'),
            const SizedBox(width: 8),
            field(_max, 'Max'),
          ],
        );
      case _FilterKind.options:
        final allSelected = widget.options.every(
          (o) => _selected.contains(o.value),
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _optionTile(
              label: 'Select all',
              checked: allSelected,
              bold: true,
              onTap: () => setState(() {
                _selected = allSelected
                    ? <String>{}
                    : {for (final option in widget.options) option.value};
              }),
            ),
            const Divider(height: 1, color: _bulkUpdateBorder),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  for (final option in widget.options)
                    _optionTile(
                      label: option.label,
                      checked: _selected.contains(option.value),
                      onTap: () => setState(() {
                        if (!_selected.add(option.value)) {
                          _selected.remove(option.value);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ],
        );
      case _FilterKind.date:
        Widget dateButton(
          String label,
          DateTime? value, {
          required bool isFrom,
        }) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: value ?? DateTime.now(),
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (picked == null || !mounted) return;
              setState(() => isFrom ? _from = picked : _to = picked);
            },
            child: InputDecorator(
              decoration: _BulkUpdateGrid._inputDecoration().copyWith(
                labelText: label,
              ),
              child: Text(
                value == null ? 'Any' : _formatFilterDate(value),
                style: _bulkUpdateFieldTextStyle.copyWith(
                  color: value == null ? AppColors.textSecondary : null,
                ),
              ),
            ),
          ),
        );
        return Row(
          children: [
            dateButton('From', _from, isFrom: true),
            const SizedBox(width: 8),
            dateButton('To', _to, isFrom: false),
          ],
        );
    }
  }

  Widget _optionTile({
    required String label,
    required bool checked,
    required VoidCallback onTap,
    bool bold = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Checkbox(
              value: checked,
              onChanged: (_) => onTap(),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              activeColor: AppColors.primary,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: _bulkUpdateFieldTextStyle.copyWith(
                  fontWeight: bold ? FontWeight.w500 : FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BulkUpdateLeadingCell extends StatelessWidget {
  const _BulkUpdateLeadingCell({required this.width, required this.child});

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: _cellHorizontalPadding,
        ),
        child: Align(alignment: Alignment.centerLeft, child: child),
      ),
    );
  }
}

class _BulkUpdateFlexCell extends StatelessWidget {
  const _BulkUpdateFlexCell({
    required this.flex,
    required this.child,
    this.verticalPadding = 4,
  });

  final int flex;
  final Widget child;
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: flex,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: _cellHorizontalPadding,
          vertical: verticalPadding,
        ),
        child: Align(alignment: Alignment.centerLeft, child: child),
      ),
    );
  }
}
