import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_app_bar.dart';
import 'package:billing_baba/features/referral/presentation/referral_code_section.dart';
import 'package:billing_baba/features/subscription/application/apple/apple_iap_providers.dart';
import 'package:billing_baba/features/subscription/application/apple/apple_iap_service.dart';
import 'package:billing_baba/features/subscription/application/payment_state_provider.dart';
import 'package:billing_baba/features/subscription/application/subscription_checkout_session_provider.dart';
import 'package:billing_baba/features/subscription/application/subscription_plans_provider.dart';
import 'package:billing_baba/features/subscription/application/subscription_server_pricing.dart';
import 'package:billing_baba/features/subscription/presentation/mobile/utils/subscription_price_format.dart';
import 'package:billing_baba/features/subscription/presentation/mobile/widgets/apple_subscription_terms.dart';
import 'package:billing_baba/features/subscription/presentation/mobile/widgets/coupon_input_section.dart';
import 'package:billing_baba/features/subscription/presentation/mobile/widgets/expandable_gstin_field.dart';
import 'package:billing_baba/features/subscription/presentation/mobile/widgets/order_price_breakdown.dart';
import 'package:billing_baba/features/subscription/presentation/mobile/widgets/selected_plan_summary_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class ReviewOrderSummaryPage extends ConsumerStatefulWidget {
  const ReviewOrderSummaryPage({super.key});

  @override
  ConsumerState<ReviewOrderSummaryPage> createState() =>
      _ReviewOrderSummaryPageState();
}

class _ReviewOrderSummaryPageState
    extends ConsumerState<ReviewOrderSummaryPage> {
  var _isPaying = false;

  Future<void> _handlePay(double total) async {
    if (_isPaying) return;
    setState(() => _isPaying = true);

    ref.read(paymentStateProvider.notifier).reset();
    if (!mounted) return;
    await context.push(AppRoutes.subscriptionPaymentProcessing);
    if (mounted) setState(() => _isPaying = false);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(subscriptionCheckoutSessionProvider);
    final plansAsync = ref.watch(subscriptionPlansProvider);

    if (session == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: const MobileAppBar(
          title: 'Review Order',
          showBackButton: true,
          showBusinessHeader: false,
          showNotification: false,
          showSettings: false,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Checkout session expired.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  onPressed: () => context.go(AppRoutes.plansPricing),
                  child: const Text('Back to Plans'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return plansAsync.when(
      loading: () => const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: const MobileAppBar(
          title: 'Review Order Summary',
          showBackButton: true,
          showBusinessHeader: false,
          showNotification: false,
          showSettings: false,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Unable to load plan pricing. Please try again.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  onPressed: () =>
                      ref.read(subscriptionPlansProvider.notifier).reload(),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
      data: (plans) {
        final serverPlan = SubscriptionServerPricing.planFor(
          plans,
          session.input.planType,
          catalogPlanId: session.input.catalogPlanId,
        );
        if (serverPlan == null) {
          return const Scaffold(
            backgroundColor: AppColors.background,
            appBar: MobileAppBar(
              title: 'Review Order Summary',
              showBackButton: true,
              showBusinessHeader: false,
              showNotification: false,
              showSettings: false,
            ),
            body: Center(
              child: Text(
                'Selected plan is not available for purchase.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
          );
        }

        final pricing = SubscriptionServerPricing.fromPlanAmount(
          serverPlan.amount,
          couponDiscountOnTaxable: session.couponDiscountOnTaxable,
        );
        final paymentState = ref.watch(paymentStateProvider);
        final isApple = AppConfig.useAppleBilling;
        final appleProduct = isApple
            ? ref
                  .watch(applePlanProductsProvider)
                  .whenOrNull(
                    data: (products) => products[serverPlan.id],
                  )
            : null;

        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: const MobileAppBar(
            title: 'Review Order Summary',
            showBackButton: true,
            showBusinessHeader: false,
            showNotification: false,
            showSettings: false,
          ),
          body: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.md,
                    AppSpacing.lg,
                    AppSpacing.lg,
                  ),
                  children: [
                    SelectedPlanSummaryCard(input: session.input),
                    const SizedBox(height: AppSpacing.md),
                    if (isApple) ...[
                      if (appleProduct != null)
                        AppleSubscriptionTerms(
                          product: appleProduct,
                          durationLabel: serverPlan.durationLabel,
                        )
                      else
                        const _AppleProductsStatus(),
                      const SizedBox(height: AppSpacing.md),
                      const _RestorePurchasesButton(),
                    ] else ...[
                      OrderPriceBreakdown(pricing: pricing),
                      const SizedBox(height: AppSpacing.md),
                      const _ServerPricingNotice(),
                    ],
                    if (!isApple) ...[
                      const SizedBox(height: AppSpacing.md),
                      CouponInputSection(
                        appliedCouponCode: session.appliedCouponCode,
                        onApply: (code) async {
                          return ref
                              .read(
                                subscriptionCheckoutSessionProvider.notifier,
                              )
                              .applyCoupon(code);
                        },
                        onRemove: () => ref
                            .read(subscriptionCheckoutSessionProvider.notifier)
                            .removeCoupon(),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    const ReferralCodeSection(),
                    if (!isApple) ...[
                      const SizedBox(height: AppSpacing.md),
                      ExpandableGstinField(
                        initialValue: session.gstin,
                        onChanged: (value) => ref
                            .read(subscriptionCheckoutSessionProvider.notifier)
                            .updateGstin(value),
                      ),
                    ],
                  ],
                ),
              ),
              _StickyPayCta(
                total: pricing.total,
                label: isApple
                    ? (appleProduct == null
                          ? null
                          : 'Subscribe · ${appleProduct.price}')
                    : null,
                disabled: isApple && appleProduct == null,
                isLoading: _isPaying || paymentState.isLoading,
                onPressed: () => _handlePay(pricing.total),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AppleProductsStatus extends ConsumerWidget {
  const _AppleProductsStatus();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(applePlanProductsProvider);
    return products.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (error, _) => _AppleProductsError(
        message: AppleIapService.describeError(error),
        onRetry: () => ref.invalidate(applePlanProductsProvider),
      ),
      data: (_) => _AppleProductsError(
        message:
            'This plan is not available on the App Store right now. '
            'Please try again later.',
        onRetry: () => ref.invalidate(applePlanProductsProvider),
      ),
    );
  }
}

class _AppleProductsError extends StatelessWidget {
  const _AppleProductsError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
      ],
    );
  }
}

/// Required by App Review: a visible way to restore existing purchases.
class _RestorePurchasesButton extends ConsumerStatefulWidget {
  const _RestorePurchasesButton();

  @override
  ConsumerState<_RestorePurchasesButton> createState() =>
      _RestorePurchasesButtonState();
}

class _RestorePurchasesButtonState
    extends ConsumerState<_RestorePurchasesButton> {
  var _busy = false;

  Future<void> _restore() async {
    setState(() => _busy = true);
    final result = await ref.read(appleIapServiceProvider).restore();
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.isSuccess
              ? 'Subscription restored.'
              : (result.message ?? 'Nothing to restore.'),
        ),
      ),
    );
    if (result.isSuccess) context.go(AppRoutes.plansPricing);
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: TextButton(
        onPressed: _busy ? null : _restore,
        child: _busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Restore Purchases'),
      ),
    );
  }
}

class _ServerPricingNotice extends StatelessWidget {
  const _ServerPricingNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F0FF),
        borderRadius: AppRadius.mdBorder,
        border: Border.all(color: const Color(0xFFD8CCFF)),
      ),
      child: const Text(
        'The payable amount is confirmed by our servers when checkout opens. '
        'Coupons and multi-year pricing are not applied to Razorpay checkout yet.',
        style: TextStyle(
          fontSize: 12,
          color: AppColors.textSecondary,
          height: 1.4,
        ),
      ),
    );
  }
}

class _StickyPayCta extends StatelessWidget {
  const _StickyPayCta({
    required this.total,
    required this.isLoading,
    required this.onPressed,
    this.label,
    this.disabled = false,
  });

  final double total;
  final String? label;
  final bool disabled;
  final bool isLoading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: Colors.grey.shade200)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: isLoading || disabled ? null : onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              shape: RoundedRectangleBorder(
                borderRadius: AppRadius.mdBorder,
              ),
            ),
            child: isLoading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    label ?? 'Pay ${formatSubscriptionPrice(total)} Now',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
