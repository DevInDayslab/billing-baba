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
      _selectedOnly || _modifiedOnly || _categoryFilter != null;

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
          return true;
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
                  child: visible.isEmpty
                      ? Center(
                          child: Text(
                            eligible.isEmpty
                                ? 'No items available'
                                : 'No matching items',
                            style: InventoryStyles.emptyStateStyle.copyWith(
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        )
                      : _BulkUpdateGrid(
                          tab: _tab,
                          items: visible,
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
    final columns = _columnsForTab(tab, showStockColumns);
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
                    child: Text(
                      column.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _bulkUpdateHeaderLabelStyle,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const Divider(height: 1, color: _bulkUpdateBorder),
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

  List<_BulkUpdateColumn> _columnsForTab(
    BulkUpdateItemsTab tab,
    bool showStock,
  ) {
    return switch (tab) {
      BulkUpdateItemsTab.pricing => [
        _BulkUpdateColumn(
          label: 'ITEM NAME *',
          flex: 5,
          build: (context, draft, categories, onChanged) =>
              _textField(draft.name, (v) {
                draft.name = v;
                onChanged();
              }),
        ),
        _BulkUpdateColumn(
          label: 'CATEGORY',
          flex: 4,
          build: (context, draft, categories, onChanged) =>
              _categoryDropdown(draft, categories, onChanged),
        ),
        _BulkUpdateColumn(
          label: 'ITEM HSN',
          flex: 3,
          build: (context, draft, categories, onChanged) =>
              _textField(draft.hsnCode, (v) {
                draft.hsnCode = v;
                onChanged();
              }),
        ),
        _BulkUpdateColumn(
          label: 'PURCHASE',
          flex: 3,
          build: (context, draft, categories, onChanged) => _moneyField(
            draft.purchasePrice,
            (v) {
              draft.purchasePrice = v;
              onChanged();
            },
          ),
        ),
        _BulkUpdateColumn(
          label: 'PURCH. TAX',
          flex: 3,
          build: (context, draft, categories, onChanged) =>
              _taxModeDropdown(draft.purchaseTaxMode, (mode) {
                draft.purchaseTaxMode = mode;
                onChanged();
              }),
        ),
        _BulkUpdateColumn(
          label: 'SALE PRICE',
          flex: 3,
          build: (context, draft, categories, onChanged) => _moneyField(
            draft.salePrice,
            (v) {
              draft.salePrice = v;
              onChanged();
            },
          ),
        ),
        _BulkUpdateColumn(
          label: 'MRP',
          flex: 2,
          build: (context, draft, categories, onChanged) => _moneyField(
            draft.mrp,
            (v) {
              draft.mrp = v;
              onChanged();
            },
          ),
        ),
        _BulkUpdateColumn(
          label: 'SALE TAX',
          flex: 3,
          build: (context, draft, categories, onChanged) =>
              _taxModeDropdown(draft.saleTaxMode, (mode) {
                draft.saleTaxMode = mode;
                onChanged();
              }),
        ),
        _BulkUpdateColumn(
          label: 'TAX RATE',
          flex: 3,
          build: (context, draft, categories, onChanged) =>
              _taxRateDropdown(draft, onChanged),
        ),
      ],
      BulkUpdateItemsTab.stock when showStock => [
        _BulkUpdateColumn(
          label: 'ITEM NAME *',
          flex: 5,
          build: (context, draft, categories, onChanged) =>
              _textField(draft.name, (v) {
                draft.name = v;
                onChanged();
              }),
        ),
        _BulkUpdateColumn(
          label: 'OPENING QTY',
          flex: 3,
          build: (context, draft, categories, onChanged) =>
              _textField(draft.openingQuantity, (v) {
                draft.openingQuantity = v;
                draft.markOpeningTouched();
                onChanged();
              }, numeric: true),
        ),
        _BulkUpdateColumn(
          label: 'AT PRICE',
          flex: 3,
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
          label: 'AS OF DATE',
          flex: 3,
          build: (context, draft, categories, onChanged) =>
              _dateField(context, draft, onChanged),
        ),
        _BulkUpdateColumn(
          label: 'CURRENT QTY',
          flex: 3,
          build: (context, draft, categories, onChanged) => Text(
            draft.currentQuantity,
            style: _bulkUpdateFieldTextStyle,
          ),
        ),
        _BulkUpdateColumn(
          label: 'MIN STOCK',
          flex: 3,
          build: (context, draft, categories, onChanged) =>
              _textField(draft.minStock, (v) {
                draft.minStock = v;
                onChanged();
              }, numeric: true),
        ),
        _BulkUpdateColumn(
          label: 'LOCATION',
          flex: 4,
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
        _BulkUpdateColumn(
          label: 'ITEM NAME *',
          flex: 5,
          build: (context, draft, categories, onChanged) =>
              _textField(draft.name, (v) {
                draft.name = v;
                onChanged();
              }),
        ),
        _BulkUpdateColumn(
          label: 'CATEGORY',
          flex: 4,
          build: (context, draft, categories, onChanged) =>
              _categoryDropdown(draft, categories, onChanged),
        ),
        _BulkUpdateColumn(
          label: 'ITEM HSN',
          flex: 3,
          build: (context, draft, categories, onChanged) =>
              _textField(draft.hsnCode, (v) {
                draft.hsnCode = v;
                onChanged();
              }),
        ),
        _BulkUpdateColumn(
          label: 'ITEM CODE',
          flex: 3,
          build: (context, draft, categories, onChanged) =>
              _textField(draft.itemCode, (v) {
                draft.itemCode = v;
                onChanged();
              }),
        ),
      ],
    };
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
    final uniqueCategories = <String, InventoryCategory>{};
    for (final category in categories) {
      uniqueCategories.putIfAbsent(category.id, () => category);
    }
    uniqueCategories.putIfAbsent(
      uncategorizedCategoryId,
      () => InventoryCategory(
        id: uncategorizedCategoryId,
        name: 'Uncategorized',
        isUncategorized: true,
      ),
    );

    final items = uniqueCategories.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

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
    required this.label,
    required this.flex,
    required this.build,
  });

  final String label;
  final int flex;
  final Widget Function(
    BuildContext context,
    BulkItemRowDraft draft,
    List<InventoryCategory> categories,
    VoidCallback onChanged,
  )
  build;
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
