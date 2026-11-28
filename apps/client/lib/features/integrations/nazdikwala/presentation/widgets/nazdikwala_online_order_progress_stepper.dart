import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_fulfillment.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';
import 'package:flutter/material.dart';

class NazdikwalaOnlineOrderProgressStepper extends StatelessWidget {
  const NazdikwalaOnlineOrderProgressStepper({
    required this.order,
    required this.currentStep,
    super.key,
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
        label: order.fulfillmentType == 'SELF_PICKUP'
            ? 'Collected'
            : 'Delivered',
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
          NazdikwalaOrderStepDot(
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
    if (state == 'completed') return const Color(0xFF16A34A);
    return AppColors.divider;
  }
}

class NazdikwalaOrderStepDot extends StatelessWidget {
  const NazdikwalaOrderStepDot({required this.label, required this.visual});

  final String label;
  final String visual;

  @override
  Widget build(BuildContext context) {
    const completedGreen = Color(0xFF16A34A);
    final color = switch (visual) {
      'completed' => completedGreen,
      'active' => completedGreen,
      _ => AppColors.divider,
    };
    final textColor = visual == 'upcoming'
        ? AppColors.textSecondary
        : completedGreen;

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
        const SizedBox(height: 6),
        SizedBox(
          width: 88,
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.inter(
              fontSize: 11,
              color: textColor,
              height: 1.2,
            ),
          ),
        ),
      ],
    );
  }
}
