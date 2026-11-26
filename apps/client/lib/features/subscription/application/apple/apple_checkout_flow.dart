import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/subscription/application/apple/apple_iap_providers.dart';
import 'package:billing_baba/features/subscription/application/apple/apple_iap_service.dart';
import 'package:billing_baba/features/subscription/application/subscription_checkout_busy_provider.dart';
import 'package:billing_baba/features/subscription/application/subscription_checkout_session.dart';
import 'package:billing_baba/features/subscription/application/subscription_mobile_checkout_flow.dart';
import 'package:billing_baba/features/subscription/domain/models/payment_outcome.dart';
import 'package:billing_baba/features/subscription/domain/models/payment_result.dart';
import 'package:billing_baba/features/subscription/domain/models/subscription_plan_type.dart';
import 'package:billing_baba/features/subscription/domain/models/verify_payment_result.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Subscription checkout on iOS through StoreKit 2. Maps the Apple purchase
/// result onto the same result type the Razorpay flow returns, so the existing
/// processing / success / pending screens work unchanged.
class AppleCheckoutFlow {
  const AppleCheckoutFlow(this._ref);

  final Ref _ref;

  Future<SubscriptionMobileCheckoutResult> process(
    SubscriptionCheckoutSession session,
  ) async {
    final catalogPlanId = session.input.catalogPlanId;
    if (!session.input.planType.isPurchasable ||
        catalogPlanId == null ||
        catalogPlanId.isEmpty) {
      return const SubscriptionMobileCheckoutResult(
        outcome: PaymentOutcome.failed,
        errorMessage: 'Selected plan is not available for purchase.',
      );
    }

    _ref.read(subscriptionCheckoutBusyProvider.notifier).begin();
    try {
      final products = await _ref.read(applePlanProductsProvider.future);
      final product = products[catalogPlanId];
      if (product == null) {
        return const SubscriptionMobileCheckoutResult(
          outcome: PaymentOutcome.failed,
          errorMessage:
              'This plan is not available on the App Store right now. '
              'Please try again later.',
        );
      }

      final result = await _ref.read(appleIapServiceProvider).purchase(product);
      return switch (result.status) {
        ApplePurchaseStatus.success => SubscriptionMobileCheckoutResult(
          outcome: PaymentOutcome.success,
          result: PaymentResult(
            outcome: PaymentOutcome.success,
            transactionId: product.id,
            amount: product.rawPrice,
            verifyResult: VerifyPaymentResult(
              activated: true,
              plan: SubscriptionPlanType.pro,
              // A plan change returns no new expiry: show the current one.
              expiresAt:
                  result.expiresAt ??
                  DateTime.tryParse(
                    _ref.read(accountEntitlementsProvider)?.expiresAt ?? '',
                  )?.toLocal() ??
                  DateTime.now(),
            ),
          ),
        ),
        ApplePurchaseStatus.pending => SubscriptionMobileCheckoutResult(
          outcome: PaymentOutcome.pending,
          errorMessage: result.message,
          result: PaymentResult(
            outcome: PaymentOutcome.pending,
            transactionId: product.id,
            amount: product.rawPrice,
          ),
        ),
        ApplePurchaseStatus.cancelled => const SubscriptionMobileCheckoutResult(
          outcome: PaymentOutcome.failed,
          errorMessage: 'Purchase cancelled.',
        ),
        ApplePurchaseStatus.failed => SubscriptionMobileCheckoutResult(
          outcome: PaymentOutcome.failed,
          errorMessage:
              result.message ?? 'The purchase could not be completed.',
        ),
      };
    } on Object catch (error) {
      return SubscriptionMobileCheckoutResult(
        outcome: PaymentOutcome.failed,
        errorMessage: AppleIapService.describeError(error),
      );
    } finally {
      _ref.read(subscriptionCheckoutBusyProvider.notifier).end();
    }
  }
}
