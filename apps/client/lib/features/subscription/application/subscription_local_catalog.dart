import 'package:billing_baba/features/subscription/domain/models/current_subscription.dart';
import 'package:billing_baba/features/subscription/domain/models/subscription_plan_type.dart';
import 'package:billing_baba/features/subscription/domain/models/subscription_status.dart';

/// What to assume when the current plan can't be read from the server.
abstract final class SubscriptionLocalCatalog {
  static CurrentSubscription currentFallback() {
    return const CurrentSubscription(
      planType: SubscriptionPlanType.none,
      planName: 'No Plan',
      status: SubscriptionStatus.active,
    );
  }
}
