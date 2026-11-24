import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:billing_baba/features/utilities/application/import_items_library_provider.dart';
import 'package:billing_baba/features/utilities/models/library_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _border = Color(0xFFE0E0E0);
const _activeBlue = Color(0xFF1976D2);
const _selectedRowBackground = Color(0xFFE3F2FD);
const _brandChipLimit = 12;

/// "Import From Billing Baba Library" — browse the master catalogue by
/// industry / category / brand and copy selected items into the business.
///
/// Works for desktop (two-pane) and mobile (stacked) via [LayoutBuilder].
class ImportItemsLibraryContent extends ConsumerStatefulWidget {
  const ImportItemsLibraryContent({
    super.key,
    this.onBack,
    this.showHeader = true,
  });

  final VoidCallback? onBack;

  /// Desktop shows its own title row; mobile uses the Scaffold app bar.
  final bool showHeader;

  @override
  ConsumerState<ImportItemsLibraryContent> createState() =>
      _ImportItemsLibraryContentState();
}

class _ImportItemsLibraryContentState
    extends ConsumerState<ImportItemsLibraryContent> {
  final _searchController = TextEditingController();
  final _categorySearchController = TextEditingController();
  bool _showAllBrands = false;
  bool _showCategorySearch = false;

  @override
  void dispose() {
    _searchController.dispose();
    _categorySearchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(importItemsLibraryProvider);

    return ColoredBox(
      color: AppColors.background,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 760;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.showHeader) _buildHeader(),
              Expanded(
                child: state.isLoadingFilters
                    ? const Center(child: CircularProgressIndicator())
                    : state.error != null && state.industries.isEmpty
                    ? _buildError(state.error!)
                    : compact
                    ? _buildCompactBody(state)
                    : _buildWideBody(state),
              ),
              _buildFooter(state),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Row(
        children: [
          if (widget.onBack != null)
            IconButton(
              onPressed: widget.onBack,
              icon: const Icon(Icons.arrow_back),
              tooltip: 'Back',
            ),
          const SizedBox(width: AppSpacing.sm),
          const Text(
            'Import From Billing Baba Library',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError(String message) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, style: const TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton(
            onPressed: () =>
                ref.read(importItemsLibraryProvider.notifier).load(),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  // ── Layouts ────────────────────────────────────────────────────────────

  Widget _buildWideBody(ImportItemsLibraryState state) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: 340, child: _card(child: _buildCategoryPanel(state))),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.brands.isNotEmpty) ...[
                  _card(child: _buildBrandPanel(state)),
                  const SizedBox(height: AppSpacing.md),
                ],
                Expanded(child: _card(child: _buildItemsPanel(state))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactBody(ImportItemsLibraryState state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            0,
          ),
          child: Row(
            children: [
              Expanded(child: _buildSearchField()),
              const SizedBox(width: AppSpacing.sm),
              _buildIndustryFilter(state),
            ],
          ),
        ),
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            children: [
              for (final category in state.categories)
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                  child: ChoiceChip(
                    label: Text(category.name),
                    selected: state.category == category.name,
                    onSelected: (_) => _selectCategory(category.name),
                  ),
                ),
            ],
          ),
        ),
        if (state.brands.isNotEmpty)
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              children: [
                _brandChip('All', selected: state.brand == null, brand: null),
                for (final brand in state.brands)
                  _brandChip(
                    brand,
                    selected: state.brand == brand,
                    brand: brand,
                  ),
              ],
            ),
          ),
        Expanded(child: _buildItemsPanel(state, showSearch: false)),
      ],
    );
  }

  Widget _card({required Widget child}) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.mdBorder,
        border: Border.all(color: _border),
      ),
      child: ClipRRect(borderRadius: AppRadius.mdBorder, child: child),
    );
  }

  // ── Left: search, industry filter, categories ──────────────────────────

  Widget _buildCategoryPanel(ImportItemsLibraryState state) {
    final query = _categorySearchController.text.trim().toLowerCase();
    final categories = [
      for (final category in state.categories)
        if (query.isEmpty || category.name.toLowerCase().contains(query))
          category,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              if (_showCategorySearch)
                Expanded(
                  child: TextField(
                    controller: _categorySearchController,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'Search categories',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                )
              else
                const Spacer(),
              IconButton.filledTonal(
                onPressed: () => setState(() {
                  _showCategorySearch = !_showCategorySearch;
                  if (!_showCategorySearch) _categorySearchController.clear();
                }),
                icon: Icon(_showCategorySearch ? Icons.close : Icons.search),
                tooltip: 'Search categories',
              ),
              const SizedBox(width: AppSpacing.sm),
              _buildIndustryFilter(state),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: Text(
            'CATEGORY',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
              letterSpacing: 0.4,
            ),
          ),
        ),
        const Divider(height: 1, color: _border),
        Expanded(
          child: categories.isEmpty
              ? const Center(
                  child: Text(
                    'No categories found',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              : ListView.builder(
                  itemCount: categories.length,
                  itemBuilder: (context, index) {
                    final category = categories[index];
                    final isSelected = state.category == category.name;
                    return InkWell(
                      onTap: () => _selectCategory(category.name),
                      child: Container(
                        color: isSelected ? _selectedRowBackground : null,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: 14,
                        ),
                        child: Text(
                          category.name,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w400,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildIndustryFilter(ImportItemsLibraryState state) {
    final notifier = ref.read(importItemsLibraryProvider.notifier);
    return PopupMenuButton<String?>(
      tooltip: 'Filter by industry',
      onSelected: (value) {
        _showAllBrands = false;
        notifier.selectIndustry(value == '' ? null : value);
      },
      itemBuilder: (context) => [
        CheckedPopupMenuItem<String?>(
          value: '',
          checked: state.industry == null,
          child: const Text('All Industries'),
        ),
        for (final industry in state.industries)
          CheckedPopupMenuItem<String?>(
            value: industry.name,
            checked: state.industry == industry.name,
            child: Text(industry.name),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.filter_list, color: _activeBlue, size: 20),
            const SizedBox(width: 6),
            Text(
              state.industry ?? 'Filter By Industry',
              style: const TextStyle(
                color: _activeBlue,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Right: brands + items ──────────────────────────────────────────────

  Widget _buildBrandPanel(ImportItemsLibraryState state) {
    final visibleBrands = _showAllBrands
        ? state.brands
        : state.brands.take(_brandChipLimit).toList();
    final hasMore = state.brands.length > _brandChipLimit;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'SELECT BRAND',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              _brandChip('All', selected: state.brand == null, brand: null),
              for (final brand in visibleBrands)
                _brandChip(brand, selected: state.brand == brand, brand: brand),
              if (hasMore)
                TextButton(
                  onPressed: () =>
                      setState(() => _showAllBrands = !_showAllBrands),
                  child: Text(_showAllBrands ? 'View Less' : 'View More'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _brandChip(String label, {required bool selected, String? brand}) {
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () =>
            ref.read(importItemsLibraryProvider.notifier).selectBrand(brand),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? inventoryPrimaryOrange.withValues(alpha: 0.08)
                : null,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? inventoryPrimaryOrange : _border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              color: selected ? inventoryPrimaryOrange : AppColors.textPrimary,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    return TextField(
      controller: _searchController,
      onChanged: ref.read(importItemsLibraryProvider.notifier).setSearch,
      decoration: InputDecoration(
        hintText: 'Search Items',
        isDense: true,
        prefixIcon: const Icon(Icons.search, size: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
      ),
    );
  }

  Widget _buildItemsPanel(
    ImportItemsLibraryState state, {
    bool showSearch = true,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showSearch)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Select Items to import',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                SizedBox(width: 280, child: _buildSearchField()),
              ],
            ),
          ),
        Container(
          color: const Color(0xFFF5F5F5),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 6,
          ),
          child: Row(
            children: [
              Checkbox(
                value: state.allVisibleSelected,
                onChanged: state.items.isEmpty
                    ? null
                    : (value) => ref
                          .read(importItemsLibraryProvider.notifier)
                          .toggleAllVisible(selected: value ?? false),
              ),
              const Expanded(child: _HeaderText('ITEM NAME')),
              const SizedBox(
                width: 110,
                child: _HeaderText('MRP', right: true),
              ),
              const SizedBox(
                width: 120,
                child: _HeaderText('SALE PRICE', right: true),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: _border),
        Expanded(
          child: state.isLoadingItems
              ? const Center(child: CircularProgressIndicator())
              : state.items.isEmpty
              ? const Center(
                  child: Text(
                    'No items found',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              : ListView.separated(
                  itemCount: state.items.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: _border),
                  itemBuilder: (context, index) {
                    final item = state.items[index];
                    final isSelected = state.selected.containsKey(item.id);
                    return _ItemRow(
                      item: item,
                      isSelected: isSelected,
                      onChanged: (value) => ref
                          .read(importItemsLibraryProvider.notifier)
                          .toggleItem(item, selected: value),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ── Footer / actions ───────────────────────────────────────────────────

  Widget _buildFooter(ImportItemsLibraryState state) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: _border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                state.isImporting
                    ? 'Importing ${state.importCompleted} of ${state.importTotal}…'
                    : state.selectedCount == 0
                    ? 'No items selected'
                    : '${state.selectedCount} item${state.selectedCount == 1 ? '' : 's'} selected',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ),
            if (state.selectedCount > 0 && !state.isImporting)
              TextButton(
                onPressed: ref
                    .read(importItemsLibraryProvider.notifier)
                    .clearSelection,
                child: const Text('Clear'),
              ),
            const SizedBox(width: AppSpacing.sm),
            FilledButton(
              onPressed: state.selectedCount == 0 || state.isImporting
                  ? null
                  : _import,
              style: FilledButton.styleFrom(
                backgroundColor: inventoryPrimaryOrange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              child: state.isImporting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Import Selected Items',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _selectCategory(String name) {
    _showAllBrands = false;
    ref.read(importItemsLibraryProvider.notifier).selectCategory(name);
  }

  Future<void> _import() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await ref
          .read(importItemsLibraryProvider.notifier)
          .importSelected();
      if (result == null) return;

      final parts = <String>[
        if (result.successCount > 0) '${result.successCount} imported',
        if (result.skippedCount > 0)
          '${result.skippedCount} skipped (already in inventory)',
        if (result.failedCount > 0) '${result.failedCount} failed',
      ];
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result.errors.isEmpty
                ? parts.join(', ')
                : '${parts.join(', ')}. ${result.errors.first}',
          ),
        ),
      );
    } on Object catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('Import failed: $error')));
    }
  }
}

class _HeaderText extends StatelessWidget {
  const _HeaderText(this.text, {this.right = false});

  final String text;
  final bool right;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: right ? TextAlign.right : TextAlign.left,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: AppColors.textSecondary,
        letterSpacing: 0.3,
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.item,
    required this.isSelected,
    required this.onChanged,
  });

  final LibraryItem item;
  final bool isSelected;
  final ValueChanged<bool> onChanged;

  static String _money(double? value) =>
      value == null ? '-' : '₹ ${value.toStringAsFixed(2)}';

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!isSelected),
      child: Container(
        color: isSelected ? _selectedRowBackground : null,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 6,
        ),
        child: Row(
          children: [
            Checkbox(
              value: isSelected,
              onChanged: (value) => onChanged(value ?? false),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  if (item.brand != null && item.brand!.isNotEmpty)
                    Text(
                      item.brand!,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(
              width: 110,
              child: Text(
                _money(item.mrp),
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 14),
              ),
            ),
            SizedBox(
              width: 120,
              child: Text(
                _money(item.salePrice),
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
