import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/features/subscription/application/mock_coupon_service.dart';
import 'package:billing_baba/features/subscription/application/subscription_checkout_session.dart';
import 'package:billing_baba/features/subscription/application/subscription_error_mapper.dart';
import 'package:billing_baba/features/subscription/application/subscription_mobile_checkout_flow.dart';
import 'package:billing_baba/features/subscription/application/subscription_server_pricing.dart';
import 'package:billing_baba/features/subscription/application/subscription_service.dart';
import 'package:billing_baba/features/subscription/application/subscription_service_provider.dart';
import 'package:billing_baba/features/subscription/application/subscription_service_types.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final subscriptionCheckoutSessionProvider =
    NotifierProvider<
      SubscriptionCheckoutSessionNotifier,
      SubscriptionCheckoutSession?
    >(
      SubscriptionCheckoutSessionNotifier.new,
    );

class SubscriptionCheckoutSessionNotifier
    extends Notifier<SubscriptionCheckoutSession?> {
  static const _couponService = MockCouponService();

  @override
  SubscriptionCheckoutSession? build() => null;

  void startSession(SubscriptionCheckoutSession session) {
    state = session;
  }

  void updateGstin(String? gstin) {
    final current = state;
    if (current == null) return;
    state = current.copyWith(
      gstin: gstin?.trim().isEmpty ?? true ? null : gstin?.trim(),
      clearGstin: gstin == null || gstin.trim().isEmpty,
    );
  }

  /// Returns an error message, or null when the coupon was applied.
  ///
  /// Real checkout asks the server, which is the only authority on validity
  /// and amount; the debug mock-payment mode keeps its local fake coupons.
  Future<String?> applyCoupon(String code) async {
    final current = state;
    if (current == null) return 'No active checkout session.';

    if (AppConfig.subscriptionMockPayment) {
      return _applyMockCoupon(current, code);
    }

    final trimmed = code.trim();
    if (trimmed.isEmpty) return 'Enter a coupon code.';

    try {
      final service = await ref.read(subscriptionServiceProvider.future);
      final planId = await _resolvePlanId(service, current);
      if (planId == null) return 'Selected plan is not available.';

      final preview = await service.validateCoupon(
        planId: planId,
        code: trimmed,
      );
      if (!preview.isValid) {
        return preview.message ?? 'This coupon cannot be applied.';
      }

      // The session may have been replaced while the request was in flight.
      final latest = state;
      if (latest == null) return null;
      state = latest.copyWith(
        appliedCouponCode: preview.code,
        // Server amounts are GST-inclusive; pricing math works on the taxable base.
        couponDiscountOnTaxable: preview.discountAmount / 1.18,
      );
      return null;
    } on Object catch (error) {
      if (error is SubscriptionValidationException ||
          error is SubscriptionUnavailableException) {
        return SubscriptionErrorMapper.messageFor(error);
      }
      return 'Could not check the coupon. Check your connection, or continue without one.';
    }
  }

  Future<String?> _resolvePlanId(
    SubscriptionService service,
    SubscriptionCheckoutSession session,
  ) async {
    final catalogPlanId = session.input.catalogPlanId;
    if (catalogPlanId != null && catalogPlanId.isNotEmpty) {
      return catalogPlanId;
    }
    final plans = await service.getPlans();
    return SubscriptionServerPricing.planFor(plans, session.input.planType)?.id;
  }

  String? _applyMockCoupon(SubscriptionCheckoutSession current, String code) {
    final taxableBase = current.input.discountedPrice / 1.18;
    final validation = _couponService.validate(
      code: code,
      taxableBase: taxableBase,
    );

    switch (validation) {
      case MockCouponValid(:final code, :final discountOnTaxable):
        state = current.copyWith(
          appliedCouponCode: code,
          couponDiscountOnTaxable: discountOnTaxable,
        );
        return null;
      case MockCouponInvalid(:final message):
        return message;
    }
  }

  void removeCoupon() {
    final current = state;
    if (current == null) return;
    state = current.copyWith(clearCoupon: true, couponDiscountOnTaxable: 0);
  }

  void recordTransactionId(String? transactionId) {
    final current = state;
    if (current == null || transactionId == null || transactionId.isEmpty) {
      return;
    }
    state = current.copyWith(lastTransactionId: transactionId);
  }

  void recordPendingPayment(SubscriptionPendingPaymentCredentials credentials) {
    final current = state;
    if (current == null) return;
    state = current.copyWith(pendingPaymentCredentials: credentials);
  }

  void clearSession() {
    state = null;
  }
}
