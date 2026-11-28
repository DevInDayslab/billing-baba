import 'dart:async';

import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/export/presentation/desktop/widgets/module_export_actions.dart';
import 'package:billing_baba/features/print/presentation/desktop/widgets/module_print_actions.dart';
import 'package:billing_baba/features/print/presentation/desktop/widgets/sale_invoice_print_actions.dart';
import 'package:billing_baba/features/sales/application/sale_invoice_table_column_visibility_provider.dart';
import 'package:billing_baba/features/sales/application/sale_invoices_provider.dart';
import 'package:billing_baba/features/sales/application/sale_transaction_features.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_model.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_table_columns.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_invoice_actions_menu_button.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_invoice_status_badge.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_invoice_table_column_picker.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/shared/sales_table_shared.dart';
import 'package:billing_baba/shared/security/require_transaction_passcode.dart';
import 'package:billing_baba/shared/widgets/app_ellipsis_text.dart';
import 'package:billing_baba/shared/application/transaction_table_column_widths_provider.dart';
import 'package:billing_baba/shared/widgets/expandable_table_search_field.dart';
import 'package:billing_baba/shared/widgets/resizable_data_table.dart';
import 'package:billing_baba/shared/widgets/table_filters/table_filters.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

const _cardBorder = Color(0xFFE0E0E0);
const _zebraRowBg = Color(0xFFFAFAFA);

const _dateColWidth = 148.0;
const _invoiceColWidth = 96.0;
const _partyColWidth = 160.0;
const _transactionColWidth = 108.0;
const _paymentColWidth = 108.0;
const _amountColWidth = 100.0;
const _loyaltyColWidth = 108.0;
const _balanceColWidth = 96.0;
const _dueDateColWidth = 108.0;
const _statusColWidth = 88.0;
const _actionsColWidth = 96.0;
const _actionsColWidthCompact = 72.0;
const double _cellHorizontalPadding = AppSpacing.sm;
const double _cellHorizontalPaddingCompact = 6;

Future<void> _openInvoice(
  BuildContext context,
  WidgetRef ref,
  String invoiceId,
) async {
  if (!await requireTransactionPasscode(context, ref)) return;
  if (!context.mounted) return;
  await context.push('${AppRoutes.editSale}/$invoiceId');
}

class SaleInvoiceTable extends ConsumerWidget {
  const SaleInvoiceTable({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoicesAsync = ref.watch(saleInvoicesProvider);
    final paginated = ref.watch(paginatedSaleInvoicesProvider);
    final notifier = ref.read(saleInvoicesProvider.notifier);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compactToolbar = constraints.maxWidth < 520;
                return Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Transactions',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ExpandableTableSearchField(
                          hint: 'Search Data',
                          initialQuery: ref.read(
                            saleInvoiceSearchQueryProvider,
                          ),
                          onQueryChanged: ref
                              .read(saleInvoiceSearchQueryProvider.notifier)
                              .setQuery,
                        ),
                        IconButton(
                          onPressed: () =>
                              ModuleExportActions.exportSaleInvoices(
                                context,
                                ref,
                              ),
                          icon: Icon(
                            Icons.bar_chart_outlined,
                            size: compactToolbar ? 18 : 20,
                          ),
                          color: AppColors.textSecondary,
                          tooltip: 'Report',
                          visualDensity: VisualDensity.compact,
                        ),
                        _XlsChip(
                          onTap: () => ModuleExportActions.exportSaleInvoices(
                            context,
                            ref,
                          ),
                        ),
                        IconButton(
                          onPressed: () => ModulePrintActions.printSaleInvoices(
                            context,
                            ref,
                          ),
                          icon: Icon(
                            Icons.print_outlined,
                            size: compactToolbar ? 18 : 20,
                          ),
                          color: AppColors.textSecondary,
                          tooltip: 'Print',
                          visualDensity: VisualDensity.compact,
                        ),
                        if (!compactToolbar)
                          IconButton(
                            onPressed: notifier.refresh,
                            icon: const Icon(Icons.refresh, size: 20),
                            color: AppColors.textSecondary,
                            tooltip: 'Refresh',
                            visualDensity: VisualDensity.compact,
                          ),
                        const SaleInvoiceTableColumnPickerButton(),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
          const Divider(height: 1, color: _cardBorder),
          SalesPaginatedListAsyncBody(
            listAsync: invoicesAsync,
            onRetry: notifier.refresh,
            hasStaleRows: paginated.items.isNotEmpty,
            table: _SaleInvoiceTransactionsTable(items: paginated.items),
          ),
          const Divider(height: 1, color: _cardBorder),
          if (paginated.totalPages > 1)
            _PaginationRow(
              currentPage: paginated.currentPage,
              totalPages: paginated.totalPages,
            ),
        ],
      ),
    );
  }
}

class _SaleInvoiceTransactionsTable extends ConsumerStatefulWidget {
  const _SaleInvoiceTransactionsTable({required this.items});

  final List<SaleInvoiceModel> items;

  @override
  ConsumerState<_SaleInvoiceTransactionsTable> createState() =>
      _SaleInvoiceTransactionsTableState();
}

class _SaleInvoiceTransactionsTableState
    extends ConsumerState<_SaleInvoiceTransactionsTable> {
  static const _tableLayoutId = TransactionTableLayoutIds.saleInvoices;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(transactionTableColumnWidthsProvider.notifier)
          .ensureLoaded(_tableLayoutId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final filters = ref.watch(saleInvoiceFiltersProvider);
    final selectedId = ref.watch(selectedSaleInvoiceIdProvider);
    final hasActiveFilters =
        needsSaleInvoiceClientSideFiltering(filters) ||
        ref.watch(saleInvoiceSearchQueryProvider).trim().isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 900;
        final cellPadding = compact
            ? _cellHorizontalPaddingCompact
            : _cellHorizontalPadding;

        final columnFlags = SaleInvoiceTableColumnFlags.fromFeatures(
          ref.watch(saleTransactionFeaturesProvider),
        );
        final columnVisibility = ref.watch(
          saleInvoiceTableColumnVisibilityProvider,
        );
        final savedColumnWidths = ref.watch(
          transactionTableColumnWidthsProvider,
        )[_tableLayoutId];

        final rows = [
          for (var i = 0; i < widget.items.length; i++)
            SaleInvoiceTableRows.buildDataRow(
              context: context,
              ref: ref,
              invoice: widget.items[i],
              isOdd: i.isOdd,
              isSelected: widget.items[i].id == selectedId,
              compact: compact,
              cellPadding: cellPadding,
              columnFlags: columnFlags,
              columnVisibility: columnVisibility,
              onTap: () {
                final invoice = widget.items[i];
                ref
                    .read(selectedSaleInvoiceIdProvider.notifier)
                    .select(invoice.id);
                unawaited(_openInvoice(context, ref, invoice.id));
              },
            ),
        ];

        final columns = _SaleInvoiceTableColumns.build(
          context: context,
          ref: ref,
          compact: compact,
          cellPadding: cellPadding,
          columnFlags: columnFlags,
          columnVisibility: columnVisibility,
          onStatusFilter: (status) =>
              ref.read(saleInvoiceFiltersProvider.notifier).setStatus(status),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? AppSpacing.xs : AppSpacing.sm,
              ),
              child: SizedBox(
                width: constraints.maxWidth,
                child: ResizableDataTable(
                  shrinkToFit: true,
                  expandToFill: true,
                  columns: columns,
                  rows: rows,
                  columnWidthsByKey: savedColumnWidths,
                  onColumnWidthsChanged: (widths) => ref
                      .read(transactionTableColumnWidthsProvider.notifier)
                      .mergeWidths(_tableLayoutId, widths),
                ),
              ),
            ),
            if (widget.items.isEmpty)
              _EmptyTransactionsState(isFiltered: hasActiveFilters),
          ],
        );
      },
    );
  }
}

class SaleInvoiceTableRows {
  const SaleInvoiceTableRows._();

  static final _dateFormat = DateFormat('dd/MM/yyyy, HH:mm');
  static final _dateFormatCompact = DateFormat('dd/MM/yy');
  static final _dueDateFormat = DateFormat('dd/MM/yyyy');
  static final _dueDateFormatCompact = DateFormat('dd/MM/yy');
  static final _currencyFormat = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹ ',
    decimalDigits: 0,
  );

  static ResizableDataRow buildDataRow({
    required BuildContext context,
    required WidgetRef ref,
    required SaleInvoiceModel invoice,
    required bool isOdd,
    required bool isSelected,
    required VoidCallback onTap,
    bool compact = false,
    double cellPadding = _cellHorizontalPadding,
    SaleInvoiceTableColumnFlags columnFlags =
        const SaleInvoiceTableColumnFlags(),
    SaleInvoiceTableColumnVisibility columnVisibility =
        SaleInvoiceTableColumnVisibility.defaults,
  }) {
    bool showColumn(SaleInvoiceTableColumn column) =>
        saleInvoiceTableColumnShown(column, columnVisibility, columnFlags);

    final dateText = compact
        ? _dateFormatCompact.format(invoice.date)
        : _dateFormat.format(invoice.date);
    final dueText = invoice.dueDate != null
        ? (compact
              ? _dueDateFormatCompact.format(invoice.dueDate!)
              : _dueDateFormat.format(invoice.dueDate!))
        : '';

    return ResizableDataRow(
      isSelected: isSelected,
      onTap: onTap,
      backgroundColor: isOdd ? _zebraRowBg : Colors.transparent,
      cells: [
        if (showColumn(SaleInvoiceTableColumn.date))
          _DataCell(
            padding: cellPadding,
            child: Text(dateText, overflow: TextOverflow.ellipsis),
          ),
        if (showColumn(SaleInvoiceTableColumn.invoiceNo))
          _DataCell(
            padding: cellPadding,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    invoice.invoiceNo,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (!compact && invoice.syncState != SaleInvoiceSyncState.none)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: _SyncStateBadge(state: invoice.syncState),
                  ),
              ],
            ),
          ),
        if (showColumn(SaleInvoiceTableColumn.partyName))
          _DataCell(
            padding: cellPadding,
            child: Text(
              invoice.partyName,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ),
        if (showColumn(SaleInvoiceTableColumn.transactionType))
          _DataCell(
            padding: cellPadding,
            child: Text(
              invoice.transactionType,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        if (showColumn(SaleInvoiceTableColumn.paymentType))
          _DataCell(
            padding: cellPadding,
            child: Text(
              invoice.paymentType,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        if (showColumn(SaleInvoiceTableColumn.amount))
          _DataCell(
            padding: cellPadding,
            alignment: Alignment.centerRight,
            child: Text(
              _currencyFormat.format(invoice.amount),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFF2E7D32),
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        if (showColumn(SaleInvoiceTableColumn.loyalty))
          _DataCell(
            padding: cellPadding,
            alignment: Alignment.centerRight,
            child: Text(
              _currencyFormat.format(invoice.loyaltyRedeemed),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        if (showColumn(SaleInvoiceTableColumn.balance))
          _DataCell(
            padding: cellPadding,
            alignment: Alignment.centerRight,
            child: Text(
              _currencyFormat.format(invoice.balance),
              style: invoice.balance > 0
                  ? const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFFC62828),
                      fontFeatures: [FontFeature.tabularFigures()],
                    )
                  : const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
            ),
          ),
        if (showColumn(SaleInvoiceTableColumn.dueDate))
          _DataCell(
            padding: cellPadding,
            child: Text(dueText, overflow: TextOverflow.ellipsis),
          ),
        if (showColumn(SaleInvoiceTableColumn.status))
          _DataCell(
            padding: cellPadding,
            child: SaleInvoiceStatusBadge(status: invoice.status, plain: true),
          ),
        if (showColumn(SaleInvoiceTableColumn.actions))
          _DataCell(
            padding: cellPadding,
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (!compact)
                  IconButton(
                    onPressed: () => SaleInvoicePrintActions.preview(
                      context,
                      ref,
                      invoice.id,
                      filename: SaleInvoicePrintActions.filenameFor(
                        invoice.invoiceNo,
                      ),
                    ),
                    icon: const Icon(Icons.print_outlined, size: 18),
                    color: AppColors.textSecondary,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 24,
                      minHeight: 24,
                    ),
                    tooltip: 'Print',
                  ),
                if (!compact)
                  IconButton(
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Sharing is not available yet'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.share_outlined, size: 18),
                    color: AppColors.textSecondary,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 24,
                      minHeight: 24,
                    ),
                    tooltip: 'Share',
                  ),
                SaleInvoiceActionsMenuButton(
                  invoice: invoice,
                  iconButtonConstraints: const BoxConstraints(
                    minWidth: 24,
                    minHeight: 24,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SaleInvoiceTableColumns {
  const _SaleInvoiceTableColumns._();

  static List<ResizableDataColumn> build({
    required BuildContext context,
    required WidgetRef ref,
    required ValueChanged<String> onStatusFilter,
    bool compact = false,
    double cellPadding = _cellHorizontalPadding,
    SaleInvoiceTableColumnFlags columnFlags =
        const SaleInvoiceTableColumnFlags(),
    SaleInvoiceTableColumnVisibility columnVisibility =
        SaleInvoiceTableColumnVisibility.defaults,
  }) {
    bool showColumn(SaleInvoiceTableColumn column) =>
        saleInvoiceTableColumnShown(column, columnVisibility, columnFlags);

    final dateWidth = compact ? 88.0 : _dateColWidth;
    final invoiceWidth = compact ? 72.0 : _invoiceColWidth;
    final partyWidth = compact ? 100.0 : _partyColWidth;
    final transactionWidth = compact ? 72.0 : _transactionColWidth;
    final paymentWidth = compact ? 72.0 : _paymentColWidth;
    final amountWidth = compact ? 72.0 : _amountColWidth;
    final loyaltyWidth = compact ? 72.0 : _loyaltyColWidth;
    final balanceWidth = compact ? 68.0 : _balanceColWidth;
    final dueWidth = compact ? 72.0 : _dueDateColWidth;
    final statusWidth = compact ? 64.0 : _statusColWidth;
    final actionsWidth = compact ? _actionsColWidthCompact : _actionsColWidth;
    final colMin = compact ? 40.0 : 48.0;
    final filters = ref.watch(saleInvoiceFiltersProvider);
    final filtersNotifier = ref.read(saleInvoiceFiltersProvider.notifier);
    final transactionOptions = ref.watch(
      saleInvoiceTransactionTypeFilterOptionsProvider,
    );
    final paymentOptions = ref.watch(
      saleInvoicePaymentTypeFilterOptionsProvider,
    );

    return [
      if (showColumn(SaleInvoiceTableColumn.date))
        ResizableDataColumn(
          persistenceKey: SaleInvoiceTableColumn.date.storageKey,
          initialWidth: dateWidth,
          minWidth: compact ? 64 : 96,
          maxWidth: 280,
          header: TableColumnFilterTrigger(
            config: const ColumnFilter(
              id: 'date',
              title: 'Date',
              type: FilterType.date,
            ),
            initialValue: filters.dateColumnFilter,
            onApply: (result) => filtersNotifier.setDateColumnFilter(
              FilterUtils.fromResult(result) as DateColumnFilter?,
            ),
          ),
        ),
      if (showColumn(SaleInvoiceTableColumn.invoiceNo))
        ResizableDataColumn(
          persistenceKey: SaleInvoiceTableColumn.invoiceNo.storageKey,
          initialWidth: invoiceWidth,
          minWidth: colMin,
          header: TableColumnFilterTrigger(
            config: ColumnFilter(
              id: 'invoiceNo',
              title: compact ? 'Inv…' : 'Invoice no',
              type: FilterType.text,
              hintText: 'Invoice number',
            ),
            initialValue: filters.invoiceNoColumnFilter,
            onApply: (result) => filtersNotifier.setInvoiceNoColumnFilter(
              FilterUtils.fromResult(result) as TextColumnFilter?,
            ),
          ),
        ),
      if (showColumn(SaleInvoiceTableColumn.partyName))
        ResizableDataColumn(
          persistenceKey: SaleInvoiceTableColumn.partyName.storageKey,
          initialWidth: partyWidth,
          minWidth: compact ? 72 : 100,
          maxWidth: 2000,
          shrinkPriority: 10,
          header: TableColumnFilterTrigger(
            config: ColumnFilter(
              id: 'partyName',
              title: compact ? 'Party' : 'Party Name',
              type: FilterType.text,
              hintText: 'Party name',
            ),
            initialValue: filters.partyNameColumnFilter,
            onApply: (result) => filtersNotifier.setPartyNameColumnFilter(
              FilterUtils.fromResult(result) as TextColumnFilter?,
            ),
          ),
        ),
      if (showColumn(SaleInvoiceTableColumn.transactionType))
        ResizableDataColumn(
          persistenceKey: SaleInvoiceTableColumn.transactionType.storageKey,
          initialWidth: transactionWidth,
          minWidth: colMin,
          header: TableColumnFilterTrigger(
            config: ColumnFilter(
              id: 'transaction',
              title: compact ? 'Txn' : 'Transaction',
              type: FilterType.singleSelect,
              values: transactionOptions,
            ),
            initialValue: filters.transactionTypeColumnFilter != null
                ? SelectColumnFilter(
                    value: filters.transactionTypeColumnFilter!.value,
                  )
                : null,
            onApply: (result) => filtersNotifier.setTransactionTypeColumnFilter(
              FilterUtils.fromResult(result) as SelectColumnFilter?,
            ),
          ),
        ),
      if (showColumn(SaleInvoiceTableColumn.paymentType))
        ResizableDataColumn(
          persistenceKey: SaleInvoiceTableColumn.paymentType.storageKey,
          initialWidth: paymentWidth,
          minWidth: colMin,
          header: TableColumnFilterTrigger(
            config: ColumnFilter(
              id: 'paymentType',
              title: compact ? 'Pay…' : 'Payment Type',
              type: FilterType.singleSelect,
              values: paymentOptions,
            ),
            initialValue: filters.paymentTypeColumnFilter != null
                ? SelectColumnFilter(
                    value: filters.paymentTypeColumnFilter!.value,
                  )
                : null,
            onApply: (result) => filtersNotifier.setPaymentTypeColumnFilter(
              FilterUtils.fromResult(result) as SelectColumnFilter?,
            ),
          ),
        ),
      if (showColumn(SaleInvoiceTableColumn.amount))
        ResizableDataColumn(
          persistenceKey: SaleInvoiceTableColumn.amount.storageKey,
          initialWidth: amountWidth,
          minWidth: colMin,
          header: TableColumnFilterTrigger(
            config: ColumnFilter(
              id: 'amount',
              title: compact ? 'Amt' : 'Amount',
              type: FilterType.number,
            ),
            alignment: Alignment.centerRight,
            initialValue: filters.amountColumnFilter,
            onApply: (result) => filtersNotifier.setAmountColumnFilter(
              FilterUtils.fromResult(result) as AmountColumnFilter?,
            ),
          ),
        ),
      if (showColumn(SaleInvoiceTableColumn.loyalty))
        ResizableDataColumn(
          persistenceKey: SaleInvoiceTableColumn.loyalty.storageKey,
          initialWidth: loyaltyWidth,
          minWidth: colMin,
          header: TableColumnFilterTrigger(
            config: ColumnFilter(
              id: 'loyalty',
              title: compact ? 'Loyal…' : 'Loyalty redee...',
              type: FilterType.rangeSlider,
              maxValue: 5000,
              rangeLabel: 'Loyalty points',
            ),
            alignment: Alignment.centerRight,
            initialValue: filters.loyaltyColumnFilter,
            onApply: (result) => filtersNotifier.setLoyaltyColumnFilter(
              FilterUtils.fromResult(result) as RangeSliderColumnFilter?,
            ),
          ),
        ),
      if (showColumn(SaleInvoiceTableColumn.balance))
        ResizableDataColumn(
          persistenceKey: SaleInvoiceTableColumn.balance.storageKey,
          initialWidth: balanceWidth,
          minWidth: colMin,
          header: TableColumnFilterTrigger(
            config: ColumnFilter(
              id: 'balance',
              title: compact ? 'Bal' : 'Balance',
              type: FilterType.number,
            ),
            alignment: Alignment.centerRight,
            initialValue: filters.balanceColumnFilter,
            onApply: (result) => filtersNotifier.setBalanceColumnFilter(
              FilterUtils.fromResult(result) as AmountColumnFilter?,
            ),
          ),
        ),
      if (showColumn(SaleInvoiceTableColumn.dueDate))
        ResizableDataColumn(
          persistenceKey: SaleInvoiceTableColumn.dueDate.storageKey,
          initialWidth: dueWidth,
          minWidth: colMin,
          header: TableColumnFilterTrigger(
            config: ColumnFilter(
              id: 'dueDate',
              title: compact ? 'Due' : 'Due date',
              type: FilterType.date,
            ),
            initialValue: filters.dueDateColumnFilter,
            onApply: (result) => filtersNotifier.setDueDateColumnFilter(
              FilterUtils.fromResult(result) as DateColumnFilter?,
            ),
          ),
        ),
      if (showColumn(SaleInvoiceTableColumn.status))
        ResizableDataColumn(
          persistenceKey: SaleInvoiceTableColumn.status.storageKey,
          initialWidth: statusWidth,
          minWidth: colMin,
          header: _StatusColumnFilterHeader(
            onStatusFilter: onStatusFilter,
            selectedStatus: filters.selectedStatus,
            compact: compact,
            horizontalPadding: cellPadding,
          ),
        ),
      if (showColumn(SaleInvoiceTableColumn.actions))
        ResizableDataColumn(
          persistenceKey: SaleInvoiceTableColumn.actions.storageKey,
          initialWidth: actionsWidth,
          minWidth: compact ? 56 : 72,
          maxWidth: compact ? 88 : 112,
          resizable: true,
          shrinkPriority: 0,
          header: _HeaderCell(
            label: compact ? '' : 'Actions',
            horizontalPadding: cellPadding,
          ),
        ),
    ];
  }
}

class _StatusColumnFilterHeader extends StatefulWidget {
  const _StatusColumnFilterHeader({
    required this.onStatusFilter,
    required this.selectedStatus,
    this.compact = false,
    this.horizontalPadding = _cellHorizontalPadding,
  });

  final ValueChanged<String> onStatusFilter;
  final String selectedStatus;
  final bool compact;
  final double horizontalPadding;

  @override
  State<_StatusColumnFilterHeader> createState() =>
      _StatusColumnFilterHeaderState();
}

class _StatusColumnFilterHeaderState extends State<_StatusColumnFilterHeader> {
  final LayerLink _layerLink = LayerLink();
  final GlobalKey _triggerKey = GlobalKey();
  OverlayEntry? _overlayEntry;

  static const _headerStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: AppColors.textSecondary,
  );

  static const _statusOptions = [
    'All Status',
    'Cancelled',
    'Paid',
    'Overdue',
    'Unpaid',
    'Partial',
  ];

  @override
  void dispose() {
    _removeOverlay();
    super.dispose();
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  void _toggleMenu() {
    if (_overlayEntry != null) {
      _removeOverlay();
      return;
    }
    _showMenu();
  }

  void _showMenu() {
    final renderBox =
        _triggerKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize) return;

    final overlay = Overlay.of(context);

    _overlayEntry = OverlayEntry(
      builder: (overlayContext) {
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _removeOverlay,
              ),
            ),
            CompositedTransformFollower(
              link: _layerLink,
              showWhenUnlinked: false,
              targetAnchor: Alignment.bottomLeft,
              offset: const Offset(0, 4),
              child: Material(
                elevation: 4,
                shadowColor: Colors.black26,
                color: AppColors.surface,
                borderRadius: AppRadius.mdBorder,
                clipBehavior: Clip.antiAlias,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 160),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final option in _statusOptions)
                        _StatusFilterMenuItem(
                          label: option,
                          isSelected: option == widget.selectedStatus,
                          onTap: () {
                            _removeOverlay();
                            widget.onStatusFilter(option);
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

    overlay.insert(_overlayEntry!);
  }

  @override
  Widget build(BuildContext context) {
    final isActive = widget.selectedStatus != 'All Status';

    return CompositedTransformTarget(
      link: _layerLink,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: widget.horizontalPadding,
          vertical: AppSpacing.sm,
        ),
        child: SizedBox(
          width: double.infinity,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.compact ? 'Sts' : 'Status',
                  style: _headerStyle,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              InkWell(
                key: _triggerKey,
                onTap: _toggleMenu,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(
                    Icons.filter_list,
                    size: 14,
                    color: isActive
                        ? AppColors.primary
                        : AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusFilterMenuItem extends StatelessWidget {
  const _StatusFilterMenuItem({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  static const _hoverColor = Color(0xFFF5F5F5);

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        hoverColor: _hoverColor,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 20,
                child: isSelected
                    ? Center(
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: Colors.black87,
                            shape: BoxShape.circle,
                          ),
                        ),
                      )
                    : null,
              ),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell({
    required this.label,
    this.horizontalPadding = _cellHorizontalPadding,
  });

  static const _headerStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: AppColors.textSecondary,
  );

  final String label;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    if (label.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: AppSpacing.sm,
      ),
      child: Text(
        label,
        style: _headerStyle,
        overflow: TextOverflow.ellipsis,
        maxLines: 1,
      ),
    );
  }
}

class _DataCell extends StatelessWidget {
  const _DataCell({
    required this.child,
    this.alignment = Alignment.centerLeft,
    this.padding = _cellHorizontalPadding,
  });

  final Widget child;
  final Alignment alignment;
  final double padding;

  static const _dataStyle = TextStyle(
    fontSize: 13,
    color: AppColors.textPrimary,
  );

  @override
  Widget build(BuildContext context) {
    return DefaultTextStyle(
      style: _dataStyle,
      overflow: TextOverflow.ellipsis,
      maxLines: 1,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: padding,
          vertical: AppSpacing.sm,
        ),
        child: Align(
          alignment: alignment,
          widthFactor: 1,
          child: wrapEllipsisTooltipChild(child),
        ),
      ),
    );
  }
}

class _EmptyTransactionsState extends StatelessWidget {
  const _EmptyTransactionsState({this.isFiltered = false});

  final bool isFiltered;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.xxl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.receipt_long_outlined,
            size: 48,
            color: AppColors.textSecondary.withValues(alpha: 0.5),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            isFiltered ? 'No matching transactions' : 'No sale invoices found',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            isFiltered
                ? 'Try adjusting your filters or clear them to see all results.'
                : 'Create your first sale to get started.',
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _XlsChip extends StatelessWidget {
  const _XlsChip({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: 4,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFE8F5E9),
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: const Text(
            'xls',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF2E7D32),
            ),
          ),
        ),
      ),
    );
  }
}

class _PaginationRow extends ConsumerWidget {
  const _PaginationRow({
    required this.currentPage,
    required this.totalPages,
  });

  final int currentPage;
  final int totalPages;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filtersNotifier = ref.read(saleInvoiceFiltersProvider.notifier);
    final canGoPrevious = currentPage > 1;
    final canGoNext = currentPage < totalPages;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TextButton(
            onPressed: canGoPrevious
                ? () => filtersNotifier.setPage(currentPage - 1)
                : null,
            child: Text(
              'Previous',
              style: TextStyle(
                fontSize: 13,
                color: canGoPrevious
                    ? AppColors.textPrimary
                    : AppColors.textSecondary.withValues(alpha: 0.5),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          ..._buildPageNumbers(filtersNotifier),
          const SizedBox(width: AppSpacing.sm),
          TextButton(
            onPressed: canGoNext
                ? () => filtersNotifier.setPage(currentPage + 1)
                : null,
            child: Text(
              'Next',
              style: TextStyle(
                fontSize: 13,
                color: canGoNext
                    ? AppColors.textPrimary
                    : AppColors.textSecondary.withValues(alpha: 0.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildPageNumbers(SaleInvoiceFilters filtersNotifier) {
    // Show at most 7 page buttons: first, last, current, and neighbours
    // with ellipsis gaps — never renders more than 7 _PageNumber widgets
    final pages = <Widget>[];

    final rangeStart = (currentPage - 2).clamp(1, totalPages);
    final rangeEnd = (currentPage + 2).clamp(1, totalPages);

    // Always show first page
    if (rangeStart > 1) {
      pages.add(
        _PageNumber(
          page: 1,
          isActive: currentPage == 1,
          onTap: () => filtersNotifier.setPage(1),
        ),
      );
      if (rangeStart > 2) {
        pages.add(
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '...',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
        );
      }
    }

    // Middle window
    for (var page = rangeStart; page <= rangeEnd; page++) {
      if (pages.isNotEmpty) pages.add(const SizedBox(width: AppSpacing.xs));
      pages.add(
        _PageNumber(
          page: page,
          isActive: page == currentPage,
          onTap: () => filtersNotifier.setPage(page),
        ),
      );
    }

    // Always show last page
    if (rangeEnd < totalPages) {
      if (rangeEnd < totalPages - 1) {
        pages.add(
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '...',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
        );
      }
      pages.add(const SizedBox(width: AppSpacing.xs));
      pages.add(
        _PageNumber(
          page: totalPages,
          isActive: currentPage == totalPages,
          onTap: () => filtersNotifier.setPage(totalPages),
        ),
      );
    }

    return pages;
  }
}

class _PageNumber extends StatelessWidget {
  const _PageNumber({
    required this.page,
    required this.isActive,
    required this.onTap,
  });

  final int page;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFFEEEEEE) : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: isActive ? null : Border.all(color: _cardBorder),
        ),
        child: Text(
          '$page',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: isActive ? AppColors.textPrimary : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _SyncStateBadge extends StatelessWidget {
  const _SyncStateBadge({required this.state});

  final SaleInvoiceSyncState state;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (state) {
      SaleInvoiceSyncState.savedLocally => ('Local', const Color(0xFF1565C0)),
      SaleInvoiceSyncState.syncing => ('Syncing', const Color(0xFFF57C00)),
      SaleInvoiceSyncState.synced => ('Synced', const Color(0xFF2E7D32)),
      SaleInvoiceSyncState.conflict => ('Conflict', const Color(0xFFC62828)),
      SaleInvoiceSyncState.none => ('', Colors.transparent),
    };

    if (label.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
