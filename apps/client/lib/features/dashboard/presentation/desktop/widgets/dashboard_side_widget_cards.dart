import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/dashboard/models/dashboard_model.dart';
import 'package:billing_baba/features/dashboard/models/requests/dashboard_requests.dart';
import 'package:billing_baba/features/dashboard/presentation/desktop/widgets/dashboard_empty_state.dart';
import 'package:billing_baba/features/dashboard/presentation/desktop/widgets/dashboard_metric_card.dart';
import 'package:billing_baba/features/dashboard/presentation/desktop/widgets/dashboard_typography.dart';
import 'package:billing_baba/features/inventory/domain/expiring_stock.dart';
import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:billing_baba/shared/layout/dashboard_layout.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

final _currencyFormat = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 0,
);

/// Card shell for one right-column dashboard widget.
class DashboardSideWidgetTile extends StatelessWidget {
  const DashboardSideWidgetTile({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final padding = DashboardLayoutScope.of(context).sideWidgetPadding;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: DashboardDecor.cardRadius,
        border: Border.all(
          color: DashboardMetricCard.borderColor,
          width: DashboardLayout.sideWidgetBorderWidth,
        ),
        boxShadow: DashboardDecor.cardShadow,
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _SideMetricContent extends StatelessWidget {
  const _SideMetricContent({
    required this.title,
    required this.value,
    required this.subtitle,
  });

  final String title;
  final String value;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: DashboardTypography.sideWidgetTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          subtitle,
          style: DashboardTypography.metadata,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          value,
          style: DashboardTypography.sideWidgetValue,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class DashboardPurchasesSideWidget extends StatelessWidget {
  const DashboardPurchasesSideWidget({
    required this.purchases,
    required this.period,
    super.key,
  });

  final DashboardPurchasesModel purchases;
  final DashboardPeriod period;

  @override
  Widget build(BuildContext context) {
    return DashboardSideWidgetTile(
      child: _SideMetricContent(
        title: 'Purchases',
        subtitle: period.label,
        value: _currencyFormat.format(purchases.totalAmount),
      ),
    );
  }
}

class DashboardExpensesSideWidget extends StatelessWidget {
  const DashboardExpensesSideWidget({
    required this.expenses,
    required this.period,
    super.key,
  });

  final double expenses;
  final DashboardPeriod period;

  @override
  Widget build(BuildContext context) {
    return DashboardSideWidgetTile(
      child: _SideMetricContent(
        title: 'Expenses',
        subtitle: period.label,
        value: _currencyFormat.format(expenses),
      ),
    );
  }
}

class DashboardLowStockSideWidget extends StatelessWidget {
  const DashboardLowStockSideWidget({required this.inventory, super.key});

  final DashboardInventoryModel inventory;

  @override
  Widget build(BuildContext context) {
    final items = inventory.lowStockItems;

    return DashboardSideWidgetTile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Low Stocks Items',
                  style: DashboardTypography.sideWidgetTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(
                onPressed: () => context.go(AppRoutes.items),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('See More', style: DashboardTypography.link),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (items.isEmpty)
            const Row(
              children: [
                Icon(
                  Icons.check_circle_outline,
                  size: AppIconSize.sm,
                  color: DashboardColors.incoming,
                ),
                SizedBox(width: AppSpacing.xs + 2),
                Expanded(
                  child: Text(
                    'Everything is sufficiently stocked',
                    style: DashboardTypography.metadata,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            )
          else
            for (var i = 0; i < items.take(3).length; i++) ...[
              if (i > 0)
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: DashboardColors.divider,
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: _LowStockRow(item: items[i]),
              ),
            ],
        ],
      ),
    );
  }
}

class _LowStockRow extends StatelessWidget {
  const _LowStockRow({required this.item});

  final DashboardLowStockItemModel item;

  @override
  Widget build(BuildContext context) {
    final qty = item.quantity;
    final qtyText = qty == qty.roundToDouble()
        ? qty.toInt().toString()
        : qty.toStringAsFixed(1);

    return Row(
      children: [
        Expanded(
          child: Text(
            item.itemName,
            style: DashboardTypography.supportingLabel.copyWith(
              color: AppColors.textPrimary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text(
          qtyText,
          style: DashboardTypography.supportingLabel.copyWith(
            fontWeight: FontWeight.w600,
            color: item.isNegative
                ? DashboardColors.outgoing
                : AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class DashboardStockValueSideWidget extends StatelessWidget {
  const DashboardStockValueSideWidget({required this.stockValue, super.key});

  final double stockValue;

  @override
  Widget build(BuildContext context) {
    return DashboardSideWidgetTile(
      child: _SideMetricContent(
        title: 'Stock Value',
        subtitle: 'As of now',
        value: _currencyFormat.format(stockValue),
      ),
    );
  }
}

class DashboardCashInHandSideWidget extends StatelessWidget {
  const DashboardCashInHandSideWidget({required this.cashIn, super.key});

  final double cashIn;

  @override
  Widget build(BuildContext context) {
    return DashboardSideWidgetTile(
      child: _SideMetricContent(
        title: 'Cash In Hand',
        subtitle: 'Today',
        value: _currencyFormat.format(cashIn),
      ),
    );
  }
}

class DashboardBankBalanceSideWidget extends StatelessWidget {
  const DashboardBankBalanceSideWidget({required this.bankBalance, super.key});

  final double bankBalance;

  @override
  Widget build(BuildContext context) {
    return DashboardSideWidgetTile(
      child: _SideMetricContent(
        title: 'Total Bank Balance',
        subtitle: 'As of Now',
        value: _currencyFormat.format(bankBalance),
      ),
    );
  }
}

class DashboardSideWidgetsEmptyState extends StatelessWidget {
  const DashboardSideWidgetsEmptyState({super.key});

  @override
  Widget build(BuildContext context) {
    return const DashboardSideWidgetTile(
      child: DashboardEmptyState(
        icon: Icons.widgets_outlined,
        title: 'It Looks So Empty In Here!',
        subtitle:
            'Add one of our widgets to get started and view your business operations.',
      ),
    );
  }
}


/// Right-column card listing the batches that expired or are about to.
class DashboardExpiringSoonSideWidget extends StatelessWidget {
  const DashboardExpiringSoonSideWidget({
    required this.inventory,
    this.onSeeMore,
    super.key,
  });

  final DashboardInventoryModel inventory;
  final VoidCallback? onSeeMore;

  @override
  Widget build(BuildContext context) {
    final rows = inventory.expiringItems.take(3).toList();

    return DashboardSideWidgetTile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Expiring Soon',
                  style: DashboardTypography.sideWidgetTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(
                onPressed: onSeeMore,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('See More', style: DashboardTypography.link),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (rows.isEmpty)
            const Row(
              children: [
                Icon(
                  Icons.check_circle_outline,
                  size: AppIconSize.sm,
                  color: DashboardColors.incoming,
                ),
                SizedBox(width: AppSpacing.xs + 2),
                Expanded(
                  child: Text(
                    'Nothing expiring soon',
                    style: DashboardTypography.metadata,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            )
          else
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0)
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: DashboardColors.divider,
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: _ExpiringRow(row: rows[i]),
              ),
            ],
        ],
      ),
    );
  }
}

class _ExpiringRow extends StatelessWidget {
  const _ExpiringRow({required this.row});

  final ExpiringStockRow row;

  @override
  Widget build(BuildContext context) {
    final urgent =
        row.status == ExpiryStatus.expired ||
        row.status == ExpiryStatus.critical;
    final color = urgent ? DashboardColors.outgoing : const Color(0xFFB45309);
    final label = row.daysLeft < 0 ? 'Expired' : '${row.daysLeft}d';

    return Row(
      children: [
        Expanded(
          child: Text(
            row.itemName,
            style: DashboardTypography.supportingLabel.copyWith(
              color: AppColors.textPrimary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text(
          label,
          style: DashboardTypography.supportingLabel.copyWith(
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}
