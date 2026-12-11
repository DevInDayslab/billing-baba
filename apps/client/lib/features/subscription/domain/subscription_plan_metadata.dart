import 'package:billing_baba/features/subscription/domain/models/subscription_plan_type.dart';

/// Client-side overlay merged onto live API plan catalog responses.
class SubscriptionPlanMetadata {
  const SubscriptionPlanMetadata({
    required this.description,
    required this.durationLabel,
    required this.deviceLimit,
    required this.licenseType,
    this.badge,
    this.isPopular = false,
  });

  final String description;
  final String durationLabel;
  final int deviceLimit;
  final String licenseType;
  final String? badge;
  final bool isPopular;
}

const Map<SubscriptionPlanType, SubscriptionPlanMetadata>
subscriptionPlanMetadataRegistry = {
  SubscriptionPlanType.gold: SubscriptionPlanMetadata(
    description:
        'Essential billing and inventory tools for growing businesses.',
    durationLabel: '1 Year',
    deviceLimit: 2,
    licenseType: 'Desktop + Mobile',
  ),
  SubscriptionPlanType.platinum: SubscriptionPlanMetadata(
    description: 'Advanced features for scaling businesses with full control.',
    durationLabel: '1 Year',
    deviceLimit: 5,
    licenseType: 'Desktop + Mobile',
    badge: 'Most Popular',
    isPopular: true,
  ),
  SubscriptionPlanType.pro: SubscriptionPlanMetadata(
    description:
        'Full access to Billing Baba — billing, inventory, POS, and sync.',
    durationLabel: 'Flexible',
    deviceLimit: 99,
    licenseType: 'Full access',
    isPopular: true,
  ),
};

SubscriptionPlanMetadata metadataFor(SubscriptionPlanType planType) {
  return subscriptionPlanMetadataRegistry[planType] ??
      subscriptionPlanMetadataRegistry[SubscriptionPlanType.gold]!;
}
