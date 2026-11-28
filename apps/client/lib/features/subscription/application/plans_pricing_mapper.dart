import 'package:billing_baba/features/plans_pricing/models/plan_model.dart';
import 'package:billing_baba/features/subscription/domain/models/current_subscription.dart';
import 'package:billing_baba/features/subscription/domain/models/subscription_plan.dart';
import 'package:billing_baba/features/subscription/domain/models/subscription_plan_type.dart';
import 'package:billing_baba/features/subscription/domain/subscription_plan_metadata.dart';

class PlansPricingViewData {
  const PlansPricingViewData({
    required this.plans,
    required this.catalogPlans,
    required this.comparisonFeatures,
  });

  final List<PricingPlan> plans;
  final List<SubscriptionPlan> catalogPlans;
  final List<PlanFeature> comparisonFeatures;

  /// API catalog is Billing Baba Pro tiers (multiple durations), not Gold/Platinum.
  bool get isProCatalog =>
      catalogPlans.isNotEmpty &&
      catalogPlans.every((plan) => plan.planType == SubscriptionPlanType.pro);
}

class PlansPricingMapper {
  const PlansPricingMapper._();

  static String billingPeriodLabel(SubscriptionPlan plan) {
    final parts = plan.title.split(' — ');
    if (parts.length > 1) {
      return parts.last.trim();
    }
    return switch (plan.durationDays) {
      >= 365 => '1 Year',
      >= 180 => '6 Months',
      >= 90 => '3 Months',
      >= 30 => '1 Month',
      _ => '${plan.durationDays} days',
    };
  }

  static PlansPricingViewData build({
    required List<SubscriptionPlan> plans,
    required CurrentSubscription current,
  }) {
    final sortedCatalog = [...plans]
      ..sort((a, b) => a.durationDays.compareTo(b.durationDays));

    final isProCatalog =
        sortedCatalog.isNotEmpty &&
        sortedCatalog.every(
          (plan) => plan.planType == SubscriptionPlanType.pro,
        );

    if (isProCatalog) {
      return PlansPricingViewData(
        plans: const [],
        catalogPlans: sortedCatalog,
        comparisonFeatures: subscriptionComparisonFeatures,
      );
    }

    final pricingPlans = sortedCatalog
        .map((plan) => _toPricingPlan(plan, current))
        .toList();

    return PlansPricingViewData(
      plans: pricingPlans,
      catalogPlans: sortedCatalog,
      comparisonFeatures: subscriptionComparisonFeatures,
    );
  }

  static PricingPlan _toPricingPlan(
    SubscriptionPlan plan,
    CurrentSubscription current,
  ) {
    final metadata = metadataFor(plan.planType);
    final pricing = <PlanPriceKey, PlanPricing>{};

    for (final entry in metadata.priceMultipliers.entries) {
      final key = entry.key;
      final multiplier = entry.value;
      final discountedPrice = plan.amount * multiplier;
      final originalPrice = discountedPrice * metadata.originalPriceMultiplier;
      final months = key.$2 == PlanDuration.threeYears ? 36 : 12;

      pricing[key] = PlanPricing(
        originalPrice: originalPrice,
        discountedPrice: discountedPrice,
        perMonthPrice: discountedPrice / months,
        ctaLabel: _ctaLabel(
          planType: plan.planType,
          current: current,
        ),
      );
    }

    return PricingPlan(
      name: plan.title,
      isMostPopular: plan.isPopular,
      featuresByPlatform: metadata.cardFeatures,
      pricing: pricing,
    );
  }

  static String _ctaLabel({
    required SubscriptionPlanType planType,
    required CurrentSubscription current,
  }) {
    return switch (planType) {
      SubscriptionPlanType.gold =>
        current.isActiveGold ? 'Renew Gold' : 'Get Vyapar Gold',
      SubscriptionPlanType.platinum =>
        current.isActivePlatinum
            ? 'Renew Platinum'
            : current.isActiveGold
            ? 'Upgrade to Platinum'
            : 'Get Vyapar Platinum',
      SubscriptionPlanType.pro =>
        current.planType == SubscriptionPlanType.pro && current.hasActivePlan
            ? 'Renew Pro'
            : 'Subscribe Now',
      SubscriptionPlanType.none => 'Buy Now',
    };
  }
}
