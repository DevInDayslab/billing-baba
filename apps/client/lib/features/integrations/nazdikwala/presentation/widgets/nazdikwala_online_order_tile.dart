import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_fulfillment.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_status_chip.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

typedef NazdikwalaFulfillmentHandler = void Function(
  NazdikwalaFulfillmentAction action,
);

class NazdikwalaOnlineOrderTile extends StatefulWidget {
  const NazdikwalaOnlineOrderTile({
    required this.order,
    required this.onAccept,
    required this.onReject,
    required this.onFinalize,
    this.onFulfillment,
    this.isBusy = false,
    super.key,
  });

  final NazdikwalaOnlineOrder order;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final VoidCallback? onFinalize;
  final NazdikwalaFulfillmentHandler? onFulfillment;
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
    final fulfillmentActions = resolveFulfillmentActions(order);
    final paymentBlocked = isPaymentBlockingFulfillment(order);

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
                  if (order.status == 'accepted' && currentStep != null) ...[
                    const SizedBox(height: 12),
                    _FulfillmentStepper(order: order, currentStep: currentStep),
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
                ],
              ),
            ),
          ],
          if (paymentBlocked) ...[
            const Divider(height: 1, color: AppColors.divider),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text(
                'Confirm customer payment in Nazdikwala before fulfillment.',
                style: AppTypography.inter(
                  fontSize: 12,
                  color: AppColors.warning,
                ),
              ),
            ),
          ],
          if (_hasActions) ...[
            const Divider(height: 1, color: AppColors.divider),
            Padding(
              padding: const EdgeInsets.all(12),
              child: _ActionArea(
                isBusy: widget.isBusy,
                onAccept: widget.onAccept,
                onReject: widget.onReject,
                onFinalize: widget.onFinalize,
                onFulfillment: widget.onFulfillment,
                fulfillmentActions: fulfillmentActions,
              ),
            ),
          ],
        ],
      ),
    );
  }

  bool get _hasActions =>
      widget.onAccept != null ||
      widget.onReject != null ||
      widget.onFinalize != null ||
      (widget.onFulfillment != null &&
          resolveFulfillmentActions(widget.order).isNotEmpty);

  static String _formatReceived(DateTime at) {
    final local = at.toLocal();
    final time =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    final day = '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/${local.year}';
    return '$day · $time';
  }
}

class _FulfillmentStepper extends StatelessWidget {
  const _FulfillmentStepper({
    required this.order,
    required this.currentStep,
  });

  final NazdikwalaOnlineOrder order;
  final NazdikwalaFulfillmentStep currentStep;

  @override
  Widget build(BuildContext context) {
    final steps = <({String label, NazdikwalaFulfillmentStep step})>[
      (label: 'Accepted', step: NazdikwalaFulfillmentStep.accepted),
      if (showPreparingStep(order))
        (
          label: order.needsPreparation ? 'Preparing' : 'Ready',
          step: NazdikwalaFulfillmentStep.preparing,
        ),
      if (showOutForDeliveryStep(order))
        (
          label: 'Out for delivery',
          step: NazdikwalaFulfillmentStep.outForDelivery,
        ),
      (
        label: order.fulfillmentType == 'SELF_PICKUP' ? 'Collected' : 'Delivered',
        step: NazdikwalaFulfillmentStep.delivered,
      ),
    ];

    return Row(
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          if (i > 0)
            Expanded(
              child: Container(
                height: 2,
                color: _connectorColor(steps[i - 1].step, currentStep),
              ),
            ),
          _StepDot(
            label: steps[i].label,
            visual: stepVisualState(steps[i].step, currentStep),
          ),
        ],
      ],
    );
  }

  Color _connectorColor(
    NazdikwalaFulfillmentStep left,
    NazdikwalaFulfillmentStep current,
  ) {
    final state = stepVisualState(left, current);
    if (state == 'completed') return AppColors.primary.withValues(alpha: 0.45);
    return AppColors.divider;
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({required this.label, required this.visual});

  final String label;
  final String visual;

  @override
  Widget build(BuildContext context) {
    final color = switch (visual) {
      'completed' => AppColors.primary,
      'active' => AppColors.primary,
      _ => AppColors.divider,
    };
  final textColor = visual == 'upcoming'
        ? AppColors.textSecondary
        : AppColors.primary;

    return Column(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: visual == 'upcoming' ? AppColors.surface : color,
            border: Border.all(color: color, width: 2),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: 72,
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.inter(
              fontSize: 10,
              color: textColor,
              height: 1.2,
            ),
          ),
        ),
      ],
    );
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
    required this.onAccept,
    required this.onReject,
    required this.onFinalize,
    required this.onFulfillment,
    required this.fulfillmentActions,
  });

  final bool isBusy;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final VoidCallback? onFinalize;
  final NazdikwalaFulfillmentHandler? onFulfillment;
  final List<NazdikwalaFulfillmentAction> fulfillmentActions;

  @override
  Widget build(BuildContext context) {
    if (onReject != null && onAccept != null) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: isBusy ? null : onReject,
              child: const Text('Decline'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              onPressed: isBusy ? null : onAccept,
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
              child: isBusy ? _busyIndicator() : const Text('Accept order'),
            ),
          ),
        ],
      );
    }

    if (onFulfillment != null && fulfillmentActions.isNotEmpty) {
      NazdikwalaFulfillmentAction? selectedPrimary;
      for (final action in fulfillmentActions) {
        if (action.isPrimary) {
          selectedPrimary = action;
          break;
        }
      }
      final primaryAction = selectedPrimary ?? fulfillmentActions.last;
      final secondary =
          fulfillmentActions.where((a) => !a.isPrimary).toList();

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton(
            onPressed: isBusy ? null : () => onFulfillment!(primaryAction),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            child: isBusy ? _busyIndicator() : Text(primaryAction.label),
          ),
          for (final action in secondary) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: isBusy ? null : () => onFulfillment!(action),
              child: Text(action.label),
            ),
          ],
        ],
      );
    }

    if (onFinalize != null) {
      return FilledButton.icon(
        onPressed: isBusy ? null : onFinalize,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          padding: const EdgeInsets.symmetric(vertical: 12),
        ),
        icon: isBusy ? _busyIndicator() : const Icon(LucideIcons.fileText, size: 18),
        label: const Text('Create invoice'),
      );
    }

    return const SizedBox.shrink();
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