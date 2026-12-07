import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/domain/expiring_stock.dart';
import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:billing_baba/features/reports/application/expiring_stock_report_provider.dart';
import 'package:billing_baba/features/reports/presentation/desktop/widgets/shared/report_export_actions.dart';
import 'package:billing_baba/features/reports/utils/report_export_helpers.dart';
import 'package:billing_baba/features/settings/application/expiry_tracking_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const expiringStockExportHeaders = [
  'Item Name',
  'Batch No.',
  'Quantity',
  'Expiry Date',
  'Days Left',
];

List<String> expiringStockExportRow(ExpiringStockRow row) => [
  row.itemName,
  row.batchNo,
  row.qty == row.qty.roundToDouble()
      ? row.qty.toInt().toString()
      : row.qty.toStringAsFixed(2),
  formatExpiry(row.expDate),
  row.daysLeft < 0 ? 'Expired' : '${row.daysLeft}',
];

class ExpiringStockReportContent extends ConsumerWidget {
  const ExpiringStockReportContent({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(expiryTrackingEnabledProvider);
    final filter = ref.watch(expiringReportFilterProvider);
    final warnDays = ref.watch(expiringReportWarnDaysProvider);
    final async = ref.watch(expiringStockReportProvider);

    return ColoredBox(
      color: AppColors.background,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: !enabled
            ? const Center(
                child: Text(
                  'Turn on "Track expiry dates" in Item Settings to use this '
                  'report.',
                ),
              )
            : async.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Could not load: $e')),
                data: (all) {
                  final rows = filterExpiringRows(
                    all,
                    filter,
                    warnDays: warnDays,
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'EXPIRING STOCK',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const Spacer(),
                          ReportTextActionButton(
                            label: 'Excel',
                            icon: Icons.table_chart_outlined,
                            onTap: () => reportExportTable(
                              context: context,
                              title: 'Expiring Stock',
                              filename: 'expiring-stock',
                              headers: expiringStockExportHeaders,
                              rows: [
                                for (final r in rows) expiringStockExportRow(r),
                              ],
                            ),
                          ),
                          ReportTextActionButton(
                            label: 'Print',
                            icon: Icons.print_outlined,
                            onTap: () => reportPrintTable(
                              context: context,
                              title: 'Expiring Stock',
                              headers: expiringStockExportHeaders,
                              rows: [
                                for (final r in rows) expiringStockExportRow(r),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.sm,
                        children: [
                          for (final f in ExpiringReportFilter.values)
                            ChoiceChip(
                              label: Text(f.label),
                              selected: f == filter,
                              onSelected: (_) => ref
                                  .read(expiringReportFilterProvider.notifier)
                                  .select(f),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Expanded(
                        child: rows.isEmpty
                            ? const Center(child: Text('Nothing expiring soon'))
                            : _Table(rows: rows),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }
}

class _Table extends StatelessWidget {
  const _Table({required this.rows});

  final List<ExpiringStockRow> rows;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columns: [
            for (final h in expiringStockExportHeaders)
              DataColumn(label: Text(h), numeric: h == 'Quantity'),
          ],
          rows: [
            for (final r in rows)
              DataRow(
                cells: [
                  for (final c in expiringStockExportRow(r))
                    DataCell(
                      Text(
                        c,
                        style: TextStyle(
                          color:
                              r.status == ExpiryStatus.expired ||
                                  r.status == ExpiryStatus.critical
                              ? Colors.red.shade700
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
