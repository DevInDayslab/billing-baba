import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/plans_pricing/models/plan_model.dart';
import 'package:billing_baba/features/plans_pricing/presentation/desktop/widgets/pro_catalog_plans_pricing_view.dart';
import 'package:billing_baba/features/subscription/application/plans_pricing_mapper.dart';
import 'package:billing_baba/features/subscription/application/plans_pricing_view_provider.dart';
import 'package:billing_baba/features/subscription/application/subscription_error_mapper.dart';
import 'package:billing_baba/features/subscription/domain/models/subscription_plan.dart';
import 'package:billing_baba/features/subscription/domain/models/subscription_plan_type.dart';
import 'package:billing_baba/features/subscription/domain/subscription_plan_metadata.dart';
import 'package:billing_baba/features/subscription/presentation/desktop/review_order_summary_dialog.dart';
import 'package:billing_baba/features/subscription/presentation/desktop/review_order_summary_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DesktopPlansPricingPage extends ConsumerWidget {
  const DesktopPlansPricingPage({super.key});

  Future<void> _openReviewOrder(
    BuildContext context,
    WidgetRef ref,
    SubscriptionPlan plan,
  ) async {
    final metadata = metadataFor(SubscriptionPlanType.pro);
    await showReviewOrderSummaryDialog(
      context,
      ref,
      input: ReviewOrderSummaryInput(
        planType: SubscriptionPlanType.pro,
        planName: SubscriptionPlanType.pro.displayName,
        platform: PlanPlatform.desktopMobile,
        duration: PlanDuration.oneYear,
        discountedPrice: plan.amount,
        originalPrice: plan.amount,
        licenseType: metadata.licenseType,
        deviceLimit: metadata.deviceLimit,
        durationLabel: PlansPricingMapper.billingPeriodLabel(plan),
        catalogPlanId: plan.id,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewAsync = ref.watch(plansPricingViewProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: viewAsync.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                SubscriptionErrorMapper.messageFor(error),
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                onPressed: () =>
                    ref.read(plansPricingViewProvider.notifier).reload(),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
        data: (viewData) {
          if (viewData.catalogPlans.isEmpty) {
            return const Center(
              child: Text(
                'No subscription plans are available right now.',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            );
          }
          return ProCatalogPlansPricingView(
            catalogPlans: viewData.catalogPlans,
            onSubscribe: (plan) => _openReviewOrder(context, ref, plan),
          );
        },
      ),
    );
  }
}
