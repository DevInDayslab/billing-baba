import 'dart:async';
import 'dart:math' as math;

import 'package:billing_baba/core/network/offline_ui_messages.dart';
import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/hidden_ledger/application/hidden_ledger_service.dart';
import 'package:billing_baba/features/hidden_ledger/models/hidden_ledger_entry.dart';
import 'package:billing_baba/features/hidden_ledger/models/hidden_ledger_filters.dart';
import 'package:billing_baba/features/hidden_ledger/models/paginated_hidden_ledger_entries.dart';
import 'package:billing_baba/features/hidden_ledger/presentation/desktop/widgets/hidden_ledger_entry_detail_sheet.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_list_table_row.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:billing_baba/features/parties/presentation/desktop/parties_desktop_layout.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_page_title_bar.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_date_range_picker.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_filter_dropdown.dart';
import 'package:billing_baba/shared/widgets/app_ellipsis_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

const _minTableWidth = 960.0;

class DesktopHiddenLedgerListPage extends ConsumerStatefulWidget {
  const DesktopHiddenLedgerListPage({
    this.embedded = false,
    this.onSettingsTap,
    super.key,
  });

  final bool embedded;

  /// When set (embedded mode), a settings gear is shown in the filter row.
  final VoidCallback? onSettingsTap;

  @override
  ConsumerState<DesktopHiddenLedgerListPage> createState() =>
      _HiddenLedgerListPageState();
}

class _HiddenLedgerListPageState
    extends ConsumerState<DesktopHiddenLedgerListPage> {
  final _searchController = TextEditingController();
  final _datePickerKey = GlobalKey<SaleDateRangePickerAnchorState>();
  Timer? _searchDebounce;

  static const _statusLabels = <String?, String>{
    null: 'All Status',
    'pending': 'Pending',
    'partial': 'Partial',
    'recovered': 'Recovered',
  };

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), _applySearch);
  }

  void _applySearch() {
    _searchDebounce?.cancel();
    final current = ref.read(hiddenLedgerFiltersStateProvider);
    if (current.searchQuery == _searchController.text) return;
    ref
        .read(hiddenLedgerFiltersStateProvider.notifier)
        .update(current.copyWith(searchQuery: _searchController.text, page: 1));
    ref.invalidate(hiddenLedgerListProvider);
  }

  void _onStatusSelected(String label) {
    final status = _statusLabels.entries
        .where((entry) => entry.value == label)
        .map((entry) => entry.key)
        .firstOrNull;
    final current = ref.read(hiddenLedgerFiltersStateProvider);
    ref
        .read(hiddenLedgerFiltersStateProvider.notifier)
        .update(
          current.copyWith(
            status: status,
            clearStatus: status == null,
            page: 1,
          ),
        );
    ref.invalidate(hiddenLedgerListProvider);
  }

  void _setDateRange(DateTimeRange range) {
    final filters = ref.read(hiddenLedgerFiltersStateProvider);
    ref
        .read(hiddenLedgerFiltersStateProvider.notifier)
        .update(filters.copyWith(from: range.start, to: range.end, page: 1));
    ref.invalidate(hiddenLedgerListProvider);
  }

  void _clearDateRange() {
    final filters = ref.read(hiddenLedgerFiltersStateProvider);
    ref
        .read(hiddenLedgerFiltersStateProvider.notifier)
        .update(
          filters.copyWith(clearFrom: true, clearTo: true, page: 1),
        );
    ref.invalidate(hiddenLedgerListProvider);
  }

  Future<void> _openEntryDetail(HiddenLedgerEntryModel entry) async {
    await showHiddenLedgerEntryDetailSheet(context, entryId: entry.id);
    if (!mounted) return;
    ref.invalidate(hiddenLedgerListProvider);
  }

  @override
  Widget build(BuildContext context) {
    final filters = ref.watch(hiddenLedgerFiltersStateProvider);
    final listAsync = ref.watch(hiddenLedgerListProvider);

    final body = _buildContentShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                Expanded(child: _buildFilterBar(filters)),
                if (listAsync.hasValue) ...[
                  const SizedBox(width: AppSpacing.md),
                  _TotalLeftOverChip(
                    total: listAsync.requireValue.totalRemaining,
                  ),
                ],
                if (widget.onSettingsTap != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  IconButton(
                    onPressed: widget.onSettingsTap,
                    icon: const Icon(Icons.settings_outlined, size: 18),
                    color: AppColors.textSecondary,
                    tooltip: 'Settings',
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1),
          Expanded(
            child: listAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => _ErrorState(
                message: OfflineUiMessages.messageFor(error),
                onRetry: () => ref.invalidate(hiddenLedgerListProvider),
              ),
              data: (page) {
                if (page.entries.isEmpty) {
                  return const _EmptyState();
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _buildTable(page.entries)),
                    const Divider(height: 1, thickness: 1),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      child: _buildPagination(page),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );

    if (widget.embedded) {
      return body;
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: PartiesDesktopLayout.titleBarPadding,
              child: PartyPageTitleBar(
                currentRoute: AppRoutes.partyHiddenLedger,
              ),
            ),
            Expanded(
              child: Padding(
                padding: PartiesDesktopLayout.workspacePadding,
                child: body,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContentShell({required Widget child}) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.lgBorder,
        border: Border.all(color: inventoryCardBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: AppRadius.lgBorder,
        child: child,
      ),
    );
  }

  Widget _buildFilterBar(HiddenLedgerFilters filters) {
    final hasDates = filters.from != null && filters.to != null;
    final dateLabel = hasDates
        ? formatSaleDateRangeLabel(
            DateTimeRange(start: filters.from!, end: filters.to!),
          )
        : 'All Dates';

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 300,
          height: 36,
          child: TextField(
            controller: _searchController,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Search party or invoice number',
              hintStyle: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
              prefixIcon: const Icon(
                Icons.search,
                color: AppColors.textSecondary,
                size: 18,
              ),
              filled: true,
              fillColor: AppColors.background,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                vertical: AppSpacing.xs,
              ),
              border: OutlineInputBorder(
                borderRadius: AppRadius.smBorder,
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: _onSearchChanged,
            onSubmitted: (_) => _applySearch(),
          ),
        ),
        SaleFilterDropdown(
          label: _statusLabels[filters.status] ?? 'All Status',
          options: _statusLabels.values.toList(),
          selected: _statusLabels[filters.status] ?? 'All Status',
          onSelected: _onStatusSelected,
        ),
        SaleDateRangePickerAnchor(
          key: _datePickerKey,
          initialRange: hasDates
              ? DateTimeRange(start: filters.from!, end: filters.to!)
              : null,
          onRangeSelected: _setDateRange,
          child: SaleFilterChip(
            label: dateLabel,
            leadingIcon: Icons.calendar_today_outlined,
            onTap: () => _datePickerKey.currentState?.toggle(),
          ),
        ),
        if (hasDates)
          IconButton(
            onPressed: _clearDateRange,
            icon: const Icon(Icons.close, size: 16),
            color: AppColors.textSecondary,
            tooltip: 'Clear dates',
            visualDensity: VisualDensity.compact,
          ),
      ],
    );
  }

  Widget _buildTable(List<HiddenLedgerEntryModel> entries) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final tableWidth = constraints.maxWidth.isFinite
            ? math.max(constraints.maxWidth, _minTableWidth)
            : _minTableWidth;

        final table = SizedBox(
          width: tableWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _HiddenLedgerTableHeader(),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < entries.length; i++)
                        InventoryListTableRow(
                          index: i,
                          onTap: () => _openEntryDetail(entries[i]),
                          child: _HiddenLedgerTableRow(
                            entry: entries[i],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );

        if (constraints.maxWidth >= _minTableWidth) {
          return table;
        }

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: tableWidth,
            height: constraints.maxHeight,
            child: table,
          ),
        );
      },
    );
  }

  Widget _buildPagination(PaginatedHiddenLedgerEntries page) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'Showing ${page.entries.length} of ${page.total} entries',
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        Row(
          children: [
            IconButton(
              onPressed: page.hasPreviousPage
                  ? () => ref
                        .read(hiddenLedgerListProvider.notifier)
                        .goToPage(page.page - 1)
                  : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Text('Page ${page.page} of ${page.totalPages}'),
            IconButton(
              onPressed: page.hasNextPage
                  ? () => ref
                        .read(hiddenLedgerListProvider.notifier)
                        .goToPage(page.page + 1)
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ],
    );
  }
}

class _TotalLeftOverChip extends StatelessWidget {
  const _TotalLeftOverChip({required this.total});

  final double total;

  static final _currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E1),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.visibility_off_outlined, size: 18),
            const SizedBox(width: AppSpacing.sm),
            const Text(
              'Total left over',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(width: AppSpacing.md),
            Text(
              _currency.format(total),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HiddenLedgerTableHeader extends StatelessWidget {
  const _HiddenLedgerTableHeader();

  static const _headerStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: AppColors.textSecondary,
    letterSpacing: 0.4,
  );

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFFF5F7FA),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm + 2,
        ),
        child: Row(
          children: const [
            Expanded(flex: 3, child: Text('PARTY', style: _headerStyle)),
            Expanded(flex: 2, child: Text('INVOICE', style: _headerStyle)),
            Expanded(
              flex: 2,
              child: Text(
                'ORIGINAL',
                style: _headerStyle,
                textAlign: TextAlign.right,
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                'RECOVERED',
                style: _headerStyle,
                textAlign: TextAlign.right,
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                'REMAINING',
                style: _headerStyle,
                textAlign: TextAlign.right,
              ),
            ),
            Expanded(flex: 2, child: Text('STATUS', style: _headerStyle)),
            Expanded(
              flex: 2,
              child: Text(
                'CREATED',
                style: _headerStyle,
                textAlign: TextAlign.right,
              ),
            ),
            SizedBox(width: 28),
          ],
        ),
      ),
    );
  }
}

class _HiddenLedgerTableRow extends StatelessWidget {
  const _HiddenLedgerTableRow({required this.entry});

  final HiddenLedgerEntryModel entry;

  static final _currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
  static final _dateFormat = DateFormat('dd MMM yyyy');

  static const _cellStyle = TextStyle(
    fontSize: 13,
    color: AppColors.textPrimary,
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: AppEllipsisText(
              entry.partyName ?? entry.partyId,
              style: _cellStyle,
            ),
          ),
          Expanded(
            flex: 2,
            child: AppEllipsisText(
              entry.invoiceNumber ?? '—',
              style: _cellStyle,
            ),
          ),
          Expanded(
            flex: 2,
            child: AppEllipsisText(
              _currency.format(entry.amount),
              textAlign: TextAlign.right,
              style: _cellStyle,
            ),
          ),
          Expanded(
            flex: 2,
            child: AppEllipsisText(
              _currency.format(entry.recoveredAmount),
              textAlign: TextAlign.right,
              style: _cellStyle,
            ),
          ),
          Expanded(
            flex: 2,
            child: AppEllipsisText(
              _currency.format(entry.remainingAmount),
              textAlign: TextAlign.right,
              style: _cellStyle,
            ),
          ),
          Expanded(
            flex: 2,
            child: _StatusChip(status: entry.status),
          ),
          Expanded(
            flex: 2,
            child: AppEllipsisText(
              entry.createdAt != null
                  ? _dateFormat.format(entry.createdAt!.toLocal())
                  : '—',
              textAlign: TextAlign.right,
              style: _cellStyle,
            ),
          ),
          const Icon(
            Icons.chevron_right,
            size: 20,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      'partial' => ('Partial', Colors.orange),
      'recovered' => ('Recovered', Colors.green),
      _ => ('Pending', Colors.amber.shade800),
    };

    return Align(
      alignment: Alignment.centerLeft,
      child: Chip(
        label: Text(label, style: const TextStyle(fontSize: 12)),
        backgroundColor: color.withValues(alpha: 0.12),
        side: BorderSide.none,
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.visibility_off_outlined,
            size: 48,
            color: AppColors.textSecondary,
          ),
          SizedBox(height: AppSpacing.sm),
          Text('No hidden ledger entries found'),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.sm),
          FilledButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
