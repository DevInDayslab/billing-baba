import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:billing_baba/features/utilities/application/import_items_library_provider.dart';
import 'package:billing_baba/features/utilities/models/library_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _border = Color(0xFFE0E0E0);
const _activeBlue = Color(0xFF1976D2);
const _selectedRowBackground = Color(0xFFE3F2FD);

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
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) =>
                  _buildBrandChips(state, constraints.maxWidth),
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
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: Text(
              'BRAND',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
                letterSpacing: 0.4,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) =>
                  _buildBrandChips(state, constraints.maxWidth),
            ),
          ),
        ],
      ),
    );
  }

  /// "All" (default) plus as many brand chips as fit in [maxWidth], then a
  /// "+N more" chip that opens the full "Select Brand" popup. The selected
  /// brand is always kept visible, right after "All".
  Widget _buildBrandChips(ImportItemsLibraryState state, double maxWidth) {
    const gap = AppSpacing.sm;
    final notifier = ref.read(importItemsLibraryProvider.notifier);
    final ordered = [
      if (state.brand != null) state.brand!,
      for (final b in state.brands)
        if (b != state.brand) b,
    ];

    var used = _BrandChip.measure('All');
    final visible = <String>[];
    for (var i = 0; i < ordered.length; i++) {
      final remaining = ordered.length - i - 1;
      final needed =
          used +
          gap +
          _BrandChip.measure(ordered[i]) +
          (remaining > 0 ? gap + _BrandChip.measure('+$remaining more') : 0);
      if (needed > maxWidth) break;
      used = used + gap + _BrandChip.measure(ordered[i]);
      visible.add(ordered[i]);
    }
    final hidden = ordered.length - visible.length;

    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: [
        _BrandChip(
          label: 'All',
          selected: state.brand == null,
          onTap: () => notifier.selectBrand(null),
        ),
        for (final b in visible)
          _BrandChip(
            label: b,
            selected: state.brand == b,
            onTap: () => notifier.selectBrand(b),
          ),
        if (hidden > 0)
          _BrandChip(
            label: '+$hidden more',
            selected: false,
            accent: true,
            onTap: () => _showBrandDialog(state),
          ),
      ],
    );
  }

  Future<void> _showBrandDialog(ImportItemsLibraryState state) async {
    final result = await showDialog<_BrandPick>(
      context: context,
      builder: (_) =>
          _SelectBrandDialog(brands: state.brands, initial: state.brand),
    );
    if (result == null || !mounted) return;
    await ref
        .read(importItemsLibraryProvider.notifier)
        .selectBrand(result.brand);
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
                width: _priceColumnWidth,
                child: Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: _HeaderText('MRP', right: true),
                ),
              ),
              const SizedBox(
                width: _priceColumnWidth,
                child: Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: _HeaderText('SALE PRICE', right: true),
                ),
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
                    final notifier = ref.read(
                      importItemsLibraryProvider.notifier,
                    );
                    return _ItemRow(
                      key: ValueKey(item.id),
                      item: item,
                      mrp: state.mrpFor(item),
                      salePrice: state.salePriceFor(item),
                      isSelected: isSelected,
                      onChanged: (value) =>
                          notifier.toggleItem(item, selected: value),
                      onMrpChanged: (value) => notifier.setMrp(item, value),
                      onSalePriceChanged: (value) =>
                          notifier.setSalePrice(item, value),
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

const double _priceColumnWidth = 130;

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.item,
    required this.mrp,
    required this.salePrice,
    required this.isSelected,
    required this.onChanged,
    required this.onMrpChanged,
    required this.onSalePriceChanged,
    super.key,
  });

  final LibraryItem item;

  /// Effective prices (library value or the user's edit).
  final double? mrp;
  final double salePrice;
  final bool isSelected;
  final ValueChanged<bool> onChanged;
  final ValueChanged<double> onMrpChanged;
  final ValueChanged<double> onSalePriceChanged;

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
              width: _priceColumnWidth,
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: _PriceField(value: mrp, onChanged: onMrpChanged),
              ),
            ),
            SizedBox(
              width: _priceColumnWidth,
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: _PriceField(
                  value: salePrice,
                  onChanged: onSalePriceChanged,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Inline editable price. Edits only change the user's own copy (held in the
/// provider's price overrides); an unparsable value is ignored and the field
/// snaps back to the last valid price when it loses focus.
class _PriceField extends StatefulWidget {
  const _PriceField({required this.value, required this.onChanged});

  final double? value;
  final ValueChanged<double> onChanged;

  @override
  State<_PriceField> createState() => _PriceFieldState();
}

class _PriceFieldState extends State<_PriceField> {
  late final TextEditingController _controller = TextEditingController(
    text: _format(widget.value),
  );
  final FocusNode _focus = FocusNode();

  static String _format(double? value) =>
      value == null ? '' : value.toStringAsFixed(2);

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _controller.text = _format(widget.value);
    });
  }

  @override
  void didUpdateWidget(covariant _PriceField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus) {
      final text = _format(widget.value);
      if (_controller.text != text) _controller.text = text;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      focusNode: _focus,
      textAlign: TextAlign.right,
      style: const TextStyle(fontSize: 14),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
      ],
      onChanged: (text) {
        final parsed = double.tryParse(text);
        if (parsed != null) widget.onChanged(parsed);
      },
      decoration: const InputDecoration(
        isDense: true,
        prefixText: '₹ ',
        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        border: OutlineInputBorder(),
      ),
    );
  }
}

/// Rounded brand pill used in the inline row and the "Select Brand" popup.
class _BrandChip extends StatelessWidget {
  const _BrandChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.accent = false,
  });

  final String label;
  final bool selected;
  final bool accent;
  final VoidCallback onTap;

  static const _padding = EdgeInsets.symmetric(horizontal: 16, vertical: 8);

  /// Rendered width of a chip with [label] (used to decide how many fit).
  static double measure(String label) {
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return painter.width + _padding.horizontal + 2;
  }

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? inventoryPrimaryOrange
        : accent
        ? _activeBlue
        : AppColors.textPrimary;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: _padding,
        decoration: BoxDecoration(
          color: selected
              ? inventoryPrimaryOrange.withValues(alpha: 0.08)
              : null,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? inventoryPrimaryOrange
                : accent
                ? _activeBlue
                : _border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            color: color,
            fontWeight: selected || accent ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

/// Dialog result; a null [brand] means "All".
class _BrandPick {
  const _BrandPick(this.brand);
  final String? brand;
}

/// "Select Brand" popup: searchable brand chips with Clear All / Apply.
class _SelectBrandDialog extends StatefulWidget {
  const _SelectBrandDialog({required this.brands, required this.initial});

  final List<String> brands;
  final String? initial;

  @override
  State<_SelectBrandDialog> createState() => _SelectBrandDialogState();
}

class _SelectBrandDialogState extends State<_SelectBrandDialog> {
  final _search = TextEditingController();
  late String? _selected = widget.initial;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final brands = [
      for (final b in widget.brands)
        if (query.isEmpty || b.toLowerCase().contains(query)) b,
    ];
    final size = MediaQuery.sizeOf(context);

    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.mdBorder),
      insetPadding: const EdgeInsets.all(AppSpacing.md),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 900,
          maxHeight: size.height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Select Brand',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 220,
                    child: TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: 'Search Brand',
                        prefixIcon: Icon(Icons.search),
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: _border),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: brands.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(AppSpacing.lg),
                        child: Center(
                          child: Text(
                            'No brands found',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        ),
                      )
                    : Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          if (query.isEmpty)
                            _chip('All', selected: _selected == null),
                          for (final b in brands)
                            _chip(b, selected: _selected == b, brand: b),
                        ],
                      ),
              ),
            ),
            const Divider(height: 1, color: _border),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => setState(() => _selected = null),
                    child: const Text('Clear All'),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  FilledButton(
                    onPressed: () =>
                        Navigator.of(context).pop(_BrandPick(_selected)),
                    child: const Text('Apply'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, {required bool selected, String? brand}) {
    return _BrandChip(
      label: label,
      selected: selected,
      onTap: () => setState(() => _selected = brand),
    );
  }
}
