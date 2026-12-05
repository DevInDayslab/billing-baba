import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/sales/application/sale_invoice_table_column_visibility_provider.dart';
import 'package:billing_baba/features/sales/application/sale_transaction_features.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_table_columns.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _menuWidth = 240.0;

class SaleInvoiceTableColumnPickerButton extends ConsumerWidget {
  const SaleInvoiceTableColumnPickerButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visibility = ref.watch(saleInvoiceTableColumnVisibilityProvider);
    final featureFlags = SaleInvoiceTableColumnFlags.fromFeatures(
      ref.watch(saleTransactionFeaturesProvider),
    );
    final notifier = ref.read(
      saleInvoiceTableColumnVisibilityProvider.notifier,
    );

    return MenuAnchor(
      style: MenuStyle(
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        elevation: const WidgetStatePropertyAll(6),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        backgroundColor: const WidgetStatePropertyAll(AppColors.surface),
      ),
      alignmentOffset: const Offset(-_menuWidth + 36, 4),
      menuChildren: [
        SizedBox(
          width: _menuWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: Text(
                  'Show columns',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              for (final column in SaleInvoiceTableColumn.values)
                if (!column.isRequired)
                  _ColumnToggleTile(
                    label: column.label,
                    value: visibility.isVisible(column),
                    enabled: switch (column) {
                      SaleInvoiceTableColumn.balance =>
                        featureFlags.showBalance,
                      SaleInvoiceTableColumn.dueDate =>
                        featureFlags.showDueDate,
                      SaleInvoiceTableColumn.status => featureFlags.showStatus,
                      _ => true,
                    },
                    subtitle: switch (column) {
                      SaleInvoiceTableColumn.balance
                          when !featureFlags.showBalance =>
                        'Enable in sale settings',
                      SaleInvoiceTableColumn.dueDate
                          when !featureFlags.showDueDate =>
                        'Enable due dates in settings',
                      SaleInvoiceTableColumn.status
                          when !featureFlags.showStatus =>
                        'Enable in sale settings',
                      _ => null,
                    },
                    onChanged: () => notifier.toggleColumn(column),
                  ),
            ],
          ),
        ),
      ],
      builder: (context, controller, child) {
        return IconButton(
          onPressed: () {
            if (controller.isOpen) {
              controller.close();
            } else {
              controller.open();
            }
          },
          icon: const Icon(Icons.view_column_outlined, size: 20),
          color: AppColors.textSecondary,
          tooltip: 'Choose columns',
          visualDensity: VisualDensity.compact,
        );
      },
    );
  }
}

class _ColumnToggleTile extends StatelessWidget {
  const _ColumnToggleTile({
    required this.label,
    required this.value,
    required this.enabled,
    required this.onChanged,
    this.subtitle,
  });

  final String label;
  final bool value;
  final bool enabled;
  final VoidCallback onChanged;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onChanged : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: Checkbox(
                value: value && enabled,
                onChanged: enabled ? (_) => onChanged() : null,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                activeColor: AppColors.primary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      color: enabled
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
