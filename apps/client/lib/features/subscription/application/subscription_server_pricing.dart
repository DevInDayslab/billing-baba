import 'package:billing_baba/features/subscription/application/subscription_order_pricing.dart';
import 'package:billing_baba/features/subscription/domain/models/subscription_plan.dart';
import 'package:billing_baba/features/subscription/domain/models/subscription_plan_type.dart';

/// Server-authoritative GST-inclusive pricing for Razorpay checkout.
class SubscriptionServerPricing {
  const SubscriptionServerPricing._();

  static const _gstRate = 0.18;

  /// [couponDiscountOnTaxable] is the server-confirmed coupon discount on the
  /// taxable base; GST and total are recomputed so total = amount - discount
  /// x 1.18, which is what Razorpay will be asked to charge.
  static SubscriptionOrderPricing fromPlanAmount(
    double amountInclusive, {
    double couponDiscountOnTaxable = 0,
  }) {
    final baseTaxable = amountInclusive / (1 + _gstRate);
    final couponDiscount = couponDiscountOnTaxable
        .clamp(0, baseTaxable)
        .toDouble();
    final subtotal = baseTaxable - couponDiscount;
    final gstAmount = subtotal * _gstRate;

    return SubscriptionOrderPricing(
      planListPrice: amountInclusive,
      planDiscount: 0,
      couponDiscount: couponDiscount,
      subtotal: subtotal,
      gstAmount: gstAmount,
      total: subtotal + gstAmount,
    );
  }

  /// Prefer [catalogPlanId]. Pro durations share [SubscriptionPlanType.pro],
  /// so a type-only match always returns the first (cheapest) plan.
  static SubscriptionPlan? planFor(
    List<SubscriptionPlan> plans,
    SubscriptionPlanType planType, {
    String? catalogPlanId,
  }) {
    if (catalogPlanId != null && catalogPlanId.isNotEmpty) {
      for (final plan in plans) {
        if (plan.id == catalogPlanId) return plan;
      }
      return null;
    }
    for (final plan in plans) {
      if (plan.planType == planType) return plan;
    }
    return null;
  }
}
