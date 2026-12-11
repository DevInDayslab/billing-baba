import 'package:billing_baba/features/subscription/domain/models/subscription_plan.dart';
import 'package:billing_baba/features/subscription/domain/models/subscription_plan_type.dart';

class PlansPricingViewData {
  const PlansPricingViewData({required this.catalogPlans});

  /// Billing Baba Pro plans from the API, shortest duration first.
  final List<SubscriptionPlan> catalogPlans;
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

  /// Only Pro plans are sold; any other plan type in the catalog is ignored.
  static PlansPricingViewData build({required List<SubscriptionPlan> plans}) {
    final catalog =
        plans.where((plan) => plan.planType == SubscriptionPlanType.pro).toList()
          ..sort((a, b) => a.durationDays.compareTo(b.durationDays));
    return PlansPricingViewData(catalogPlans: catalog);
  }
}
