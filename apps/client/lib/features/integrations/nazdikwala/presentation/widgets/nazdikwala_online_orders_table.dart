import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_status_chip.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/widgets/nazdikwala_online_order_tile.dart';
import 'package:flutter/material.dart';

class NazdikwalaOnlineOrdersTable extends StatelessWidget {
  const NazdikwalaOnlineOrdersTable({
    required this.orders,
    required this.onOpen,
    super.key,
  });

  final List<NazdikwalaOnlineOrder> orders;
  final ValueChanged<NazdikwalaOnlineOrder> onOpen;

  static const _accent = Color(0xFFF97316);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _TableHeaderRow(),
          const Divider(height: 1, color: AppColors.divider),
          Expanded(
            child: ListView.separated(
              itemCount: orders.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: AppColors.divider),
              itemBuilder: (context, index) {
                final order = orders[index];
                return _TableDataRow(
                  order: order,
                  onOpen: () => onOpen(order),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _TableHeaderRow extends StatelessWidget {
  const _TableHeaderRow();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        children: [
          Expanded(flex: 26, child: _HeaderCell('Order')),
          Expanded(flex: 22, child: _HeaderCell('Customer')),
          Expanded(flex: 14, child: _HeaderCell('Total')),
          Expanded(flex: 18, child: _HeaderCell('Status')),
          Expanded(flex: 16, child: _HeaderCell('Payment')),
          SizedBox(
            width: 72,
            child: _HeaderCell('Action', align: TextAlign.end),
          ),
        ],
      ),
    );
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell(this.label, {this.align = TextAlign.start});

  final String label;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      textAlign: align,
      style: AppTypography.inter(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.textSecondary,
      ),
    );
  }
}

class _TableDataRow extends StatelessWidget {
  const _TableDataRow({required this.order, required this.onOpen});

  final NazdikwalaOnlineOrder order;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final statusChip = resolveNazdikwalaOnlineOrderStatusChip(order);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        hoverColor: AppColors.chipBackground,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: 26,
                child: Text(
                  order.displayOrderNumber,
                  style: AppTypography.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(
                flex: 22,
                child: Text(
                  order.displayCustomerName,
                  style: AppTypography.inter(fontSize: 14),
                ),
              ),
              Expanded(
                flex: 14,
                child: Text(
                  order.displayTotalAmount,
                  style: AppTypography.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(
                flex: 18,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: NazdikwalaOnlineOrderStatusChip(data: statusChip),
                ),
              ),
              Expanded(
                flex: 16,
                child: Text(
                  order.displayPaymentTableCell,
                  style: AppTypography.inter(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              SizedBox(
                width: 72,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: onOpen,
                    style: TextButton.styleFrom(
                      foregroundColor: NazdikwalaOnlineOrdersTable._accent,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Open'),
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
