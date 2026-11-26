import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_online_orders_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_action.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_fulfillment.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_status_chip.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/widgets/nazdikwala_online_order_progress_stepper.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/widgets/nazdikwala_online_order_tile.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/widgets/nazdikwala_order_actions.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/widgets/nazdikwala_order_expired_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

class NazdikwalaOnlineOrderDetailView extends ConsumerStatefulWidget {
  const NazdikwalaOnlineOrderDetailView({
    required this.order,
    required this.onBack,
    required this.isBusy,
    required this.onAction,
    required this.onFinalize,
    super.key,
  });

  final NazdikwalaOnlineOrder order;
  final VoidCallback onBack;
  final bool isBusy;
  final ValueChanged<NazdikwalaOrderAction> onAction;
  final VoidCallback? onFinalize;

  @override
  ConsumerState<NazdikwalaOnlineOrderDetailView> createState() =>
      _NazdikwalaOnlineOrderDetailViewState();
}

class _NazdikwalaOnlineOrderDetailViewState
    extends ConsumerState<NazdikwalaOnlineOrderDetailView> {
  Timer? _acceptanceExpiryTimer;
  bool _expiredOverlayVisible = false;

  static const _accent = Color(0xFFF97316);

  @override
  void initState() {
    super.initState();
    _expiredOverlayVisible = widget.order.isAcceptanceExpired;
    _scheduleAcceptanceExpiryTimer();
    Future.microtask(_refreshOpenOrder);
  }

  Future<void> _refreshOpenOrder() async {
    if (!mounted) return;
    await ref
        .read(nazdikwalaOnlineOrdersProvider.notifier)
        .refreshOrder(widget.order.id);
  }

  @override
  void didUpdateWidget(covariant NazdikwalaOnlineOrderDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.order.id != widget.order.id ||
        oldWidget.order.acceptanceExpiresAt != widget.order.acceptanceExpiresAt ||
        oldWidget.order.nwOrderStatus != widget.order.nwOrderStatus) {
      if (widget.order.isAcceptanceExpired && !_expiredOverlayVisible) {
        setState(() => _expiredOverlayVisible = true);
      }
      _scheduleAcceptanceExpiryTimer();
    }
  }

  @override
  void dispose() {
    _acceptanceExpiryTimer?.cancel();
    super.dispose();
  }

  void _scheduleAcceptanceExpiryTimer() {
    _acceptanceExpiryTimer?.cancel();
    if (widget.order.isAcceptanceExpired) return;

    final expiresAt = widget.order.acceptanceExpiresAt;
    if (expiresAt == null) return;

    final nw = (widget.order.nwOrderStatus ?? '').toUpperCase();
    final inAcceptanceWindow =
        widget.order.status == 'pending' || nw == 'PENDING_VENDOR_ACCEPTANCE';
    if (!inAcceptanceWindow) return;

    final remaining = expiresAt.toUtc().difference(DateTime.now().toUtc());
    if (remaining <= Duration.zero) {
      _handleAcceptanceExpired();
      return;
    }
    _acceptanceExpiryTimer = Timer(remaining, _handleAcceptanceExpired);
  }

  void _handleAcceptanceExpired() {
    if (!mounted) return;
    setState(() => _expiredOverlayVisible = true);
    unawaited(_refreshOpenOrder());
  }

  bool get _showExpiredOverlay =>
      _expiredOverlayVisible || widget.order.isAcceptanceExpired;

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
    final isOpen = order.isActiveInStore;

    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextButton.icon(
              onPressed: widget.onBack,
              style: TextButton.styleFrom(
                alignment: Alignment.centerLeft,
                foregroundColor: AppColors.textSecondary,
                padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
              ),
              icon: const Icon(LucideIcons.arrowLeft, size: 16),
              label: const Text('Back to orders'),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _OrderHeaderCard(
                      order: order,
                      statusChip: statusChip,
                      onWhatsApp: () => _openWhatsApp(order),
                    ),
                    const SizedBox(height: 16),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _ProgressCard(
                              order: order,
                              currentStep: currentStep,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _ItemsCard(order: order),
                          ),
                        ],
                      ),
                    ),
                    if (NazdikwalaPaymentVerificationCard.isNeededFor(
                      order,
                    )) ...[
                      const SizedBox(height: 16),
                      NazdikwalaPaymentVerificationCard(order: order),
                    ],
                    if (NazdikwalaDeliveryCard.isNeededFor(order)) ...[
                      const SizedBox(height: 16),
                      NazdikwalaDeliveryCard(order: order),
                    ],
                    if (isOpen && blockedReason != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF7ED),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _accent.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          blockedReason,
                          style: AppTypography.inter(
                            fontSize: 13,
                            color: _accent,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
        if (!_showExpiredOverlay &&
            (actions.isNotEmpty || widget.onFinalize != null))
          Positioned(
            left: 0,
            right: 0,
            bottom: 8,
            child: _FloatingActionsBar(
              isBusy: widget.isBusy,
              actions: actions,
              onAction: widget.onAction,
              onFinalize: widget.onFinalize,
            ),
          ),
        if (_showExpiredOverlay)
          Positioned.fill(
            child: NazdikwalaOrderExpiredOverlay(
              onBackToOrders: widget.onBack,
            ),
          ),
      ],
    );
  }

  Future<void> _openWhatsApp(NazdikwalaOnlineOrder order) async {
    final phone = order.displayCustomerPhone.replaceAll(RegExp(r'\s'), '');
    if (phone == '—' || phone.isEmpty) return;
    final digits = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri.parse('https://wa.me/${digits.replaceFirst('+', '')}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

class _OrderHeaderCard extends StatelessWidget {
  const _OrderHeaderCard({
    required this.order,
    required this.statusChip,
    required this.onWhatsApp,
  });

  final NazdikwalaOnlineOrder order;
  final NazdikwalaOnlineOrderStatusChipData statusChip;
  final VoidCallback onWhatsApp;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 22),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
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
                      'ORDER',
                      style: AppTypography.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      order.displayOrderNumber,
                      style: AppTypography.inter(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (order.displayCustomerPhone != '—')
                OutlinedButton.icon(
                  onPressed: onWhatsApp,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF16A34A),
                    side: const BorderSide(color: Color(0xFFBBF7D0)),
                    backgroundColor: const Color(0xFFECFDF5),
                  ),
                  icon: const Icon(LucideIcons.messageCircle, size: 16),
                  label: const Text('WhatsApp'),
                ),
              const SizedBox(width: 10),
              NazdikwalaOnlineOrderStatusChip(data: statusChip),
            ],
          ),
          const SizedBox(height: 20),
          const Divider(height: 1, color: AppColors.divider),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _HeaderFact(
                  label: 'Customer',
                  value: order.displayCustomerName,
                ),
              ),
              Expanded(
                child: _HeaderFact(
                  label: 'Phone',
                  value: order.displayCustomerPhone,
                ),
              ),
              Expanded(
                child: _HeaderFact(
                  label: 'Pickup / Delivery',
                  value: order.displayFulfillmentModeLabel,
                  highlight: true,
                ),
              ),
              Expanded(
                child: _HeaderFact(
                  label: 'Payment',
                  value: order.displayPaymentSummary,
                ),
              ),
              Expanded(
                child: _HeaderFact(
                  label: 'Total',
                  value: order.displayTotalAmount,
                  valueStyle: AppTypography.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderFact extends StatelessWidget {
  const _HeaderFact({
    required this.label,
    required this.value,
    this.highlight = false,
    this.valueStyle,
  });

  final String label;
  final String value;
  final bool highlight;
  final TextStyle? valueStyle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.inter(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        if (highlight)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF7ED),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              value,
              style: AppTypography.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: const Color(0xFFF97316),
              ),
            ),
          )
        else
          Text(
            value,
            style: valueStyle ??
                AppTypography.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
          ),
      ],
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.order, required this.currentStep});

  final NazdikwalaOnlineOrder order;
  final NazdikwalaFulfillmentStep? currentStep;

  /// Orders that left the fulfilment path show where they ended, not a stepper.
  static String? _closedLabel(String? nwStatus) => switch (nwStatus) {
        'CANCELLED' => 'Cancelled',
        'REJECTED' => 'Rejected',
        'DISPUTED' => 'On hold: payment disputed',
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'PROGRESS',
            style: AppTypography.inter(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 24),
          if (order.isAcceptanceExpired)
            Text(
              'Not accepted',
              style: AppTypography.inter(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            )
          else if (_closedLabel(order.nwOrderStatus) case final label?)
            Text(
              label,
              style: AppTypography.inter(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            )
          else if (currentStep != null)
            NazdikwalaOnlineOrderProgressStepper(
              order: order,
              currentStep: currentStep!,
            )
          else
            Text(
              'Accept this order to begin fulfillment.',
              style: AppTypography.inter(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}

class _ItemsCard extends StatelessWidget {
  const _ItemsCard({required this.order});

  final NazdikwalaOnlineOrder order;

  @override
  Widget build(BuildContext context) {
    final lines = order.lineItems;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'ITEMS',
            style: AppTypography.inter(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 16),
          for (final line in lines) ...[
            _LineItemRow(line: line),
            const SizedBox(height: 12),
          ],
          if (lines.isEmpty)
            Text(
              'No line items',
              style: AppTypography.inter(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: AppColors.divider),
          const SizedBox(height: 12),
          Text(
            'Tax ${order.displayTaxAmount} · Delivery ${order.displayDeliveryFeeAmount}',
            style: AppTypography.inter(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Total ${order.displayTotalAmount}',
            style: AppTypography.inter(
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _LineItemRow extends StatelessWidget {
  const _LineItemRow({required this.line});

  final NazdikwalaOnlineOrderLineItem line;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppColors.chipBackground,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(
            LucideIcons.package,
            size: 18,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                line.name,
                style: AppTypography.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Qty ${line.quantity}${line.quantityLabel != null ? ' · ${line.quantityLabel}' : ''}',
                style: AppTypography.inter(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        Text(
          line.displayUnitPrice,
          style: AppTypography.inter(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _FloatingActionsBar extends StatelessWidget {
  const _FloatingActionsBar({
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
    final children = <Widget>[
      for (final action in actions)
        _BarButton(
          label: action.label,
          variant: action == primary
              ? _BarButtonVariant.primary
              : action.type.isDestructive
                  ? _BarButtonVariant.dangerOutline
                  : _BarButtonVariant.secondaryOutline,
          onPressed: isBusy ? null : () => onAction(action),
          showSpinner: isBusy && action == primary,
        ),
      if (onFinalize != null)
        _BarButton(
          label: 'Create invoice',
          variant: _BarButtonVariant.primary,
          onPressed: isBusy ? null : onFinalize,
          showSpinner: isBusy,
        ),
    ];

    if (children.isEmpty) return const SizedBox.shrink();

    return Center(
      child: Material(
        elevation: 10,
        shadowColor: Colors.black26,
        borderRadius: BorderRadius.circular(14),
        color: AppColors.surface,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.divider),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: children,
          ),
        ),
      ),
    );
  }
}

enum _BarButtonVariant { primary, secondaryOutline, dangerOutline }

class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.label,
    required this.variant,
    required this.onPressed,
    this.showSpinner = false,
  });

  final String label;
  final _BarButtonVariant variant;
  final VoidCallback? onPressed;
  final bool showSpinner;

  static const _accent = Color(0xFFF97316);

  @override
  Widget build(BuildContext context) {
    final child = showSpinner
        ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Text(label);

    return switch (variant) {
      _BarButtonVariant.primary => FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: _accent,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          ),
          child: child,
        ),
      _BarButtonVariant.dangerOutline => OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.error,
            side: const BorderSide(color: AppColors.error),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          ),
          child: child,
        ),
      _BarButtonVariant.secondaryOutline => OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          ),
          child: child,
        ),
    };
  }
}