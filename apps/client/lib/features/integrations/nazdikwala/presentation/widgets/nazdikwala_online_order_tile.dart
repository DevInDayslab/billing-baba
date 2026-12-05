import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_action.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_fulfillment.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_status_chip.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/widgets/nazdikwala_online_order_progress_stepper.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/widgets/nazdikwala_order_actions.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class NazdikwalaOnlineOrderTile extends StatefulWidget {
  const NazdikwalaOnlineOrderTile({
    required this.order,
    required this.onAction,
    required this.onFinalize,
    this.isBusy = false,
    super.key,
  });

  final NazdikwalaOnlineOrder order;
  final ValueChanged<NazdikwalaOrderAction> onAction;
  final VoidCallback? onFinalize;
  final bool isBusy;

  @override
  State<NazdikwalaOnlineOrderTile> createState() =>
      _NazdikwalaOnlineOrderTileState();
}

class _NazdikwalaOnlineOrderTileState extends State<NazdikwalaOnlineOrderTile> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final statusChip = resolveNazdikwalaOnlineOrderStatusChip(order);
    final nwStatus = order.nwOrderStatus ?? '';
    final currentStep = timelineCurrentStep(nwStatus);
    final actions = nazdikwalaOrderActions(order);
    final blockedReason = order.fulfillmentBlockedReason.isNotEmpty
        ? order.fulfillmentBlockedReason
        : isPaymentBlockingFulfillment(order)
        ? 'Confirm the customer payment before fulfilment.'
        : null;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              order.displayOrderNumber,
                              style: AppTypography.inter(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              order.displayCustomerName,
                              style: AppTypography.inter(
                                fontSize: 13,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      NazdikwalaOnlineOrderStatusChip(data: statusChip),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(
                        order.displayTotalAmount,
                        style: AppTypography.inter(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '· ${order.lineItemCount} items',
                        style: AppTypography.inter(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        _formatReceived(order.receivedAt),
                        style: AppTypography.inter(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        _expanded
                            ? LucideIcons.chevronUp
                            : LucideIcons.chevronDown,
                        size: 16,
                        color: AppColors.textSecondary,
                      ),
                    ],
                  ),
                  if (order.status == 'accepted' &&
                      nwStatus != 'DISPUTED' &&
                      currentStep != null) ...[
                    const SizedBox(height: 12),
                    NazdikwalaOnlineOrderProgressStepper(
                      order: order,
                      currentStep: currentStep,
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            const Divider(height: 1, color: AppColors.divider),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _MetaRow(
                    label: 'Fulfillment',
                    value: fulfillmentTypeLabel(order.fulfillmentType),
                  ),
                  if (order.paymentMode.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    _MetaRow(label: 'Payment', value: order.paymentMode),
                  ],
                  if (order.lineItemLabels.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Items',
                      style: AppTypography.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (final line in order.lineItemLabels.take(4))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          line,
                          style: AppTypography.inter(fontSize: 13),
                        ),
                      ),
                    if (order.lineItemLabels.length > 4)
                      Text(
                        '+${order.lineItemLabels.length - 4} more',
                        style: AppTypography.inter(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                  if (NazdikwalaDeliveryCard.isNeededFor(order)) ...[
                    const SizedBox(height: 10),
                    NazdikwalaDeliveryCard(order: order),
                  ],
                ],
              ),
            ),
          ],
          if (NazdikwalaPaymentVerificationCard.isNeededFor(order))
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: NazdikwalaPaymentVerificationCard(order: order),
            ),
          if (order.isActiveInStore && blockedReason != null) ...[
            const Divider(height: 1, color: AppColors.divider),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text(
                blockedReason,
                style: AppTypography.inter(
                  fontSize: 12,
                  color: AppColors.warning,
                ),
              ),
            ),
          ],
          if (actions.isNotEmpty || widget.onFinalize != null) ...[
            const Divider(height: 1, color: AppColors.divider),
            Padding(
              padding: const EdgeInsets.all(12),
              child: _ActionArea(
                isBusy: widget.isBusy,
                actions: actions,
                onAction: widget.onAction,
                onFinalize: widget.onFinalize,
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _formatReceived(DateTime at) {
    final local = at.toLocal();
    final time =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    final day =
        '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/${local.year}';
    return '$day · $time';
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          '$label · ',
          style: AppTypography.inter(
            fontSize: 12,
            color: AppColors.textSecondary,
          ),
        ),
        Text(value, style: AppTypography.inter(fontSize: 12)),
      ],
    );
  }
}

class _ActionArea extends StatelessWidget {
  const _ActionArea({
    required this.isBusy,
    required this.actions,
    required this.onAction,
    required this.onFinalize,
  });

  final bool isBusy;
  final List<NazdikwalaOrderAction> actions;
  final ValueChanged<NazdikwalaOrderAction> onAction;
  final VoidCallback? onFinalize;

  @override
  Widget build(BuildContext context) {
    final primary = primaryNazdikwalaOrderAction(actions);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (primary != null)
          FilledButton(
            onPressed: isBusy ? null : () => onAction(primary),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            child: isBusy ? _busyIndicator() : Text(primary.label),
          ),
        for (final action in actions)
          if (action != primary)
            OutlinedButton(
              onPressed: isBusy ? null : () => onAction(action),
              style: action.type.isDestructive
                  ? OutlinedButton.styleFrom(foregroundColor: AppColors.error)
                  : null,
              child: Text(action.label),
            ),
        if (onFinalize != null)
          FilledButton.icon(
            onPressed: isBusy ? null : onFinalize,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            icon: isBusy
                ? _busyIndicator()
                : const Icon(LucideIcons.fileText, size: 18),
            label: const Text('Create invoice'),
          ),
      ],
    );
  }

  Widget _busyIndicator() {
    return const SizedBox(
      width: 18,
      height: 18,
      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
    );
  }
}

class NazdikwalaOnlineOrderStatusChip extends StatelessWidget {
  const NazdikwalaOnlineOrderStatusChip({required this.data, super.key});

  final NazdikwalaOnlineOrderStatusChipData data;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: data.background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        data.label,
        style: AppTypography.inter(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
          color: data.accent,
        ),
      ),
    );
  }
}
