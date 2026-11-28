import 'dart:async';

import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';
import 'package:billing_baba/features/plans_pricing/models/plan_model.dart';
import 'package:billing_baba/features/plans_pricing/presentation/desktop/widgets/cancel_subscription_dialog.dart';
import 'package:billing_baba/features/plans_pricing/presentation/mobile/application/mobile_feature_comparison_data.dart';
import 'package:billing_baba/features/plans_pricing/presentation/mobile/application/mobile_plans_selection_provider.dart';
import 'package:billing_baba/features/plans_pricing/presentation/mobile/widgets/mobile_feature_comparison_sheet.dart';
import 'package:billing_baba/features/plans_pricing/presentation/mobile/widgets/mobile_plan_card.dart';
import 'package:billing_baba/features/plans_pricing/presentation/mobile/widgets/mobile_plans_pricing_more_options_sheet.dart';
import 'package:billing_baba/features/subscription/application/apple/apple_iap_providers.dart';
import 'package:billing_baba/features/subscription/application/current_subscription_provider.dart';
import 'package:billing_baba/features/subscription/application/subscription_service_provider.dart';
import 'package:billing_baba/features/subscription/application/plans_pricing_mapper.dart';
import 'package:billing_baba/features/subscription/application/plans_pricing_view_provider.dart';
import 'package:billing_baba/features/subscription/application/subscription_checkout_session.dart';
import 'package:billing_baba/features/subscription/application/subscription_checkout_session_provider.dart';
import 'package:billing_baba/features/subscription/application/subscription_error_mapper.dart';
import 'package:billing_baba/features/subscription/application/subscription_plan_type_resolver.dart';
import 'package:billing_baba/features/subscription/domain/models/subscription_plan.dart';
import 'package:billing_baba/features/subscription/domain/models/subscription_plan_type.dart';
import 'package:billing_baba/features/subscription/domain/subscription_plan_metadata.dart';
import 'package:billing_baba/features/subscription/presentation/desktop/review_order_summary_input.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Vyapar-style mobile Plans & Pricing screen with accordion plan cards.
class MobilePlansPricingPage extends ConsumerWidget {
  const MobilePlansPricingPage({super.key});

  Future<void> _cancelSubscription(BuildContext context, WidgetRef ref) async {
    final entitlements = ref.read(accountEntitlementsProvider);
    final expiresAt = entitlements?.expiresAt;
    final expiryLabel = expiresAt == null
        ? null
        : DateFormat('d MMM yyyy').format(DateTime.parse(expiresAt).toLocal());
    final confirmed = await showCancelSubscriptionDialog(
      context,
      remainingDays: entitlements?.remainingDays,
      expiresOnLabel: expiryLabel,
    );
    if (!confirmed || !context.mounted) return;

    try {
      final service = await ref.read(subscriptionServiceProvider.future);
      await service.cancelSubscription();
      await ref.read(accountEntitlementsProvider.notifier).refresh();
      await ref
          .read(currentSubscriptionStateProvider.notifier)
          .reload(showLoading: false);
      unawaited(ref.read(plansPricingViewProvider.notifier).reload());
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Subscription cancelled. Access to Billing Baba is now off. '
            'No refund was issued.',
          ),
        ),
      );
    } on Object catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(SubscriptionErrorMapper.messageFor(error))),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewAsync = ref.watch(plansPricingViewProvider);
    final entitlements = ref.watch(accountEntitlementsProvider);
    final role = ref.watch(authProvider).session?.user.role;
    final canCancel =
        entitlements != null &&
        entitlements.licensed &&
        !entitlements.isManagedByApple &&
        entitlements.status != 'cancelled' &&
        role == 'owner';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: MobileAppBar(
        title: 'Plans & Pricing',
        showBackButton: true,
        showBusinessHeader: false,
        showNotification: false,
        showSettings: false,
        actions: [
          if (canCancel)
            IconButton(
              tooltip: 'More options',
              icon: const Icon(LucideIcons.ellipsisVertical),
              onPressed: () => showMobilePlansPricingMoreOptionsSheet(
                context,
                onCancelSubscription: () => _cancelSubscription(context, ref),
              ),
            ),
        ],
      ),
      body: viewAsync.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  SubscriptionErrorMapper.messageFor(error),
                  textAlign: TextAlign.center,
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
        ),
        data: (viewData) => _PlansPricingBody(viewData: viewData),
      ),
    );
  }
}

class _PlansPricingBody extends ConsumerWidget {
  const _PlansPricingBody({required this.viewData});

  final PlansPricingViewData viewData;

  PricingPlanType _planTypeFor(PricingPlan plan) =>
      plan.isGold ? PricingPlanType.gold : PricingPlanType.platinum;

  void _openReviewOrder(
    BuildContext context,
    WidgetRef ref,
    PricingPlan plan,
    PlanPlatform platform,
    PlanDuration duration,
  ) {
    final planType = subscriptionPlanTypeFor(plan);
    final pricing = plan.pricingFor(platform, duration);
    final metadata = metadataFor(planType);

    ref
        .read(subscriptionCheckoutSessionProvider.notifier)
        .startSession(
          SubscriptionCheckoutSession(
            input: ReviewOrderSummaryInput(
              planType: planType,
              planName: plan.mobileDisplayName,
              platform: platform,
              duration: duration,
              discountedPrice: pricing.discountedPrice,
              originalPrice: pricing.originalPrice,
              licenseType: metadata.licenseType,
              deviceLimit: metadata.deviceLimit,
              durationLabel: duration.label,
            ),
          ),
        );

    unawaited(context.push(AppRoutes.subscriptionReview));
  }

  void _showAllFeaturesSheet(BuildContext context, WidgetRef ref) {
    unawaited(
      showMobileFeatureComparisonSheet(
        context: context,
        ref: ref,
        viewData: viewData,
        onPurchase: (plan) async {
          _openReviewOrder(
            context,
            ref,
            plan,
            ref.read(mobilePlansSelectionProvider).platform,
            ref.read(mobilePlansSelectionProvider).duration,
          );
        },
      ),
    );
  }

  String _ctaLabel(
    PricingPlan plan,
    PlanPlatform platform,
    PlanDuration duration,
  ) {
    final pricing = plan.pricingFor(platform, duration);
    final tierLabel = _planTypeFor(plan).comparisonTierLabel;
    if (pricing.ctaLabel.startsWith('Renew ')) {
      return 'Renew $tierLabel';
    }
    if (pricing.ctaLabel.startsWith('Upgrade ')) {
      return 'Upgrade to $tierLabel';
    }
    if (pricing.ctaLabel.startsWith('Get ')) {
      return 'Get $tierLabel';
    }
    return 'Get $tierLabel';
  }

  void _openProReviewOrder(
    BuildContext context,
    WidgetRef ref,
    SubscriptionPlan plan,
  ) {
    final metadata = metadataFor(SubscriptionPlanType.pro);
    ref
        .read(subscriptionCheckoutSessionProvider.notifier)
        .startSession(
          SubscriptionCheckoutSession(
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
          ),
        );

    unawaited(context.push(AppRoutes.subscriptionReview));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (viewData.isProCatalog) {
      return _ProCatalogPlansPricingBody(
        viewData: viewData,
        entitlements: ref.watch(accountEntitlementsProvider),
        appleProducts: AppConfig.useAppleBilling
            ? ref.watch(applePlanProductsProvider)
            : null,
        onSubscribe: (plan) => _openProReviewOrder(context, ref, plan),
        onRetryProducts: () => ref.invalidate(applePlanProductsProvider),
      );
    }

    final selection = ref.watch(mobilePlansSelectionProvider);
    final plans = viewData.plans;
    final selectedPlan = plans.firstWhere(
      (plan) => _planTypeFor(plan) == selection.selectedPlan,
      orElse: () => plans.first,
    );
    final selectedPricing = selectedPlan.pricingFor(
      selection.platform,
      selection.duration,
    );
    final priceFormat = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 0,
    );
    final ctaLabel = _ctaLabel(
      selectedPlan,
      selection.platform,
      selection.duration,
    );

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: () =>
                ref.read(plansPricingViewProvider.notifier).reload(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              children: [
                _DurationSelector(
                  selected: selection.duration,
                  onChanged: ref
                      .read(mobilePlansSelectionProvider.notifier)
                      .setDuration,
                ),
                const SizedBox(height: AppSpacing.lg),
                for (final plan in plans) ...[
                  MobilePlanCard(
                    plan: plan,
                    pricing: plan.pricingFor(
                      selection.platform,
                      selection.duration,
                    ),
                    features:
                        plan.featuresByPlatform[selection.platform] ?? const [],
                    isGold: plan.isGold,
                    isSelected: _planTypeFor(plan) == selection.selectedPlan,
                    onTap: () => ref
                        .read(mobilePlansSelectionProvider.notifier)
                        .selectPlan(_planTypeFor(plan)),
                    onViewAllFeatures:
                        _planTypeFor(plan) == selection.selectedPlan
                        ? () => _showAllFeaturesSheet(context, ref)
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
              ],
            ),
          ),
        ),
        _StickyPlanCta(
          label: ctaLabel,
          subtitle:
              '${selectedPlan.mobileDisplayName} · ${selection.duration.label} · ${priceFormat.format(selectedPricing.discountedPrice)}',
          onPressed: () => _openReviewOrder(
            context,
            ref,
            selectedPlan,
            selection.platform,
            selection.duration,
          ),
        ),
      ],
    );
  }
}

class _ProCatalogPlansPricingBody extends ConsumerStatefulWidget {
  const _ProCatalogPlansPricingBody({
    required this.viewData,
    required this.entitlements,
    required this.onSubscribe,
    this.appleProducts,
    required this.onRetryProducts,
  });

  final PlansPricingViewData viewData;
  final AccountEntitlements? entitlements;

  /// iOS only: StoreKit products by catalog plan id (null on other platforms).
  final AsyncValue<Map<String, ProductDetails>>? appleProducts;
  final ValueChanged<SubscriptionPlan> onSubscribe;

  /// Re-queries App Store products after a failed lookup.
  final VoidCallback onRetryProducts;

  @override
  ConsumerState<_ProCatalogPlansPricingBody> createState() =>
      _ProCatalogPlansPricingBodyState();
}

class _ProCatalogPlansPricingBodyState
    extends ConsumerState<_ProCatalogPlansPricingBody> {
  static final _priceFormat = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  late SubscriptionPlan _selectedPlan = widget.viewData.catalogPlans.first;

  SubscriptionPlan get _popularPlan {
    final plans = widget.viewData.catalogPlans;
    return plans.firstWhere(
      (plan) => plan.durationDays >= 30 && plan.durationDays < 90,
      orElse: () => plans.first,
    );
  }

  /// Why purchasing is unavailable on this platform, or null when it is allowed.
  /// One entitlement is shared by all platforms; to avoid double charging, the
  /// provider that owns an active plan is the only one that can renew it.
  String? _blockedReason(AccountEntitlements? e) {
    if (e == null || !e.licensed) return null;
    final isIOS = AppConfig.useAppleBilling;
    if (e.provider == 'apple') {
      return isIOS
          ? 'Your plan is active with Apple and renews automatically.'
          : 'Your plan is active through Apple (iOS). Manage or cancel it in '
                'Settings > Subscriptions on your iPhone or iPad. It renews '
                'automatically with Apple.';
    }
    if (e.provider == 'razorpay' && isIOS) {
      return 'Your plan is active through another payment method. You can '
          'renew on iOS after it expires.';
    }
    return null;
  }

  Future<void> _restorePurchases() async {
    final result = await ref.read(appleIapServiceProvider).restore();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.isSuccess
              ? 'Subscription restored.'
              : (result.message ?? 'Nothing to restore.'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final periodLabel = PlansPricingMapper.billingPeriodLabel(_selectedPlan);
    final theme = Theme.of(context);
    final isApple = widget.appleProducts != null;
    final appleProducts = widget.appleProducts?.asData?.value;
    final selectedApple = appleProducts?[_selectedPlan.id];
    final blockedReason = _blockedReason(widget.entitlements);
    final applePricesLoading = widget.appleProducts?.isLoading ?? false;
    final appStoreFailed =
        isApple &&
        blockedReason == null &&
        !applePricesLoading &&
        selectedApple == null;

    String priceFor(SubscriptionPlan plan) {
      if (!isApple) return _priceFormat.format(plan.amount);
      final product = appleProducts?[plan.id];
      if (product != null) return product.price;
      return applePricesLoading ? '…' : 'Unavailable';
    }

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.xl,
            ),
            children: [
              const _UpgradeHeader(),
              if (widget.entitlements != null &&
                  (widget.entitlements!.licensed ||
                      widget.entitlements!.expiresAt != null)) ...[
                const SizedBox(height: AppSpacing.md),
                _SubscriptionExpiryBanner(
                  entitlements: widget.entitlements!,
                ),
              ],
              if (blockedReason != null) ...[
                const SizedBox(height: AppSpacing.md),
                _ManagedElsewhereNotice(
                  message: blockedReason,
                  showManageApple:
                      isApple && widget.entitlements?.provider == 'apple',
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              for (final plan in widget.viewData.catalogPlans) ...[
                _DurationPlanCard(
                  title: PlansPricingMapper.billingPeriodLabel(plan),
                  price: priceFor(plan),
                  durationMark: _durationMark(plan),
                  isSelected: plan.id == _selectedPlan.id,
                  isPopular: plan.id == _popularPlan.id,
                  onTap: () => setState(() => _selectedPlan = plan),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              const SizedBox(height: AppSpacing.sm),
              if (isApple) ...[
                Center(
                  child: TextButton(
                    onPressed: _restorePurchases,
                    child: const Text('Restore Purchases'),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              const _WhySubscribeCard(),
            ],
          ),
        ),
        // Same sticky button as Android on every state. On iOS it waits for the
        // App Store price, retries a failed lookup, and is disabled while a
        // plan bought elsewhere is still active (no double charging).
        _StickyPlanCta(
          label: appStoreFailed ? 'Try again' : 'Subscribe Now',
          subtitle: appStoreFailed
              ? "Couldn't load prices from the App Store"
              : '${SubscriptionPlanType.pro.displayName} · $periodLabel · ${priceFor(_selectedPlan)}',
          onPressed: blockedReason != null
              ? null
              : appStoreFailed
              ? widget.onRetryProducts
              : (!isApple || selectedApple != null)
              ? () => widget.onSubscribe(_selectedPlan)
              : null,
          trailingArrow: true,
          captionStyle: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  String _durationMark(SubscriptionPlan plan) {
    return switch (plan.durationDays) {
      >= 365 => '1Y',
      >= 180 => '6',
      >= 90 => '3',
      _ => '1',
    };
  }
}

class _ManagedElsewhereNotice extends StatelessWidget {
  const _ManagedElsewhereNotice({
    required this.message,
    required this.showManageApple,
  });

  final String message;
  final bool showManageApple;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: AppRadius.mdBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            message,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.textPrimary,
              height: 1.4,
            ),
          ),
          if (showManageApple)
            TextButton(
              onPressed: () => launchUrl(
                Uri.parse('https://apps.apple.com/account/subscriptions'),
                mode: LaunchMode.externalApplication,
              ),
              child: const Text('Manage Subscription'),
            ),
        ],
      ),
    );
  }
}

class _SubscriptionExpiryBanner extends StatelessWidget {
  const _SubscriptionExpiryBanner({required this.entitlements});

  final AccountEntitlements entitlements;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final expiresAt = entitlements.expiresAt;
    final expiryLabel = expiresAt == null
        ? null
        : DateFormat('d MMM yyyy').format(DateTime.parse(expiresAt).toLocal());
    final remaining = entitlements.remainingDays;
    final cancelled = entitlements.status == 'cancelled';

    final detail = cancelled
        ? (expiryLabel == null
              ? 'This subscription is cancelled.'
              : 'Cancelled. You can use Billing Baba until $expiryLabel.')
        : expiryLabel == null
        ? 'Your subscription is active.'
        : remaining != null && remaining > 0
        ? 'Expires on $expiryLabel · $remaining days left'
        : 'Expires on $expiryLabel';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: AppRadius.mdBorder,
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            cancelled ? 'Subscription cancelled' : 'Subscription active',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            detail,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

class _UpgradeHeader extends StatelessWidget {
  const _UpgradeHeader();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Subscribe to use Billing Baba',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'One subscription unlocks the app. Pick 1 month, 3 months, 6 months, or 1 year.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        const _PlanDurationReel(),
      ],
    );
  }
}

/// Cycles the four billing lengths so the header shows real options
/// instead of a generic document icon.
class _PlanDurationReel extends StatefulWidget {
  const _PlanDurationReel();

  @override
  State<_PlanDurationReel> createState() => _PlanDurationReelState();
}

class _PlanDurationReelState extends State<_PlanDurationReel> {
  static const _options = [
    (value: '1', unit: 'MO'),
    (value: '3', unit: 'MO'),
    (value: '6', unit: 'MO'),
    (value: '1', unit: 'YR'),
  ];

  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 1600), (_) {
      if (!mounted) return;
      setState(() => _index = (_index + 1) % _options.length);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final option = _options[_index];

    return SizedBox(
      width: 88,
      height: 88,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: 0,
            bottom: 4,
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.tabActiveTint,
                borderRadius: BorderRadius.circular(22),
              ),
            ),
          ),
          Positioned(
            right: 8,
            bottom: 12,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 420),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) {
                final slide = Tween<Offset>(
                  begin: const Offset(0, 0.18),
                  end: Offset.zero,
                ).animate(animation);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(position: slide, child: child),
                );
              },
              child: Container(
                key: ValueKey('${option.value}${option.unit}'),
                width: 56,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.18),
                  ),
                  boxShadow: AppShadows.card,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      option.value,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                        height: 1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      option.unit,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: AppColors.primary.withValues(alpha: 0.7),
                        height: 1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DurationPlanCard extends StatelessWidget {
  const _DurationPlanCard({
    required this.title,
    required this.price,
    required this.durationMark,
    required this.isSelected,
    required this.isPopular,
    required this.onTap,
  });

  final String title;
  final String price;
  final String durationMark;
  final bool isSelected;
  final bool isPopular;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Material(
          color: isSelected ? AppColors.tabActiveTint : AppColors.surface,
          borderRadius: AppRadius.lgBorder,
          child: InkWell(
            onTap: onTap,
            borderRadius: AppRadius.lgBorder,
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: AppRadius.lgBorder,
                border: Border.all(
                  color: isSelected ? AppColors.primary : AppColors.divider,
                  width: isSelected ? 1.5 : 1,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.md,
                ),
                child: Row(
                  children: [
                    _DurationMark(mark: durationMark, isSelected: isSelected),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            price,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _RadioMark(isSelected: isSelected),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (isPopular)
          Positioned(
            top: -10,
            right: AppSpacing.lg,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: 3,
              ),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(LucideIcons.star, size: 11, color: Colors.white),
                  const SizedBox(width: 4),
                  Text(
                    'Most Popular',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Length of the plan as a number with a short unit, so the card
/// does not stack a calendar glyph on top of the same figure.
class _DurationMark extends StatelessWidget {
  const _DurationMark({required this.mark, required this.isSelected});

  final String mark;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isYear = mark == '1Y';
    final value = isYear ? '1' : mark;
    final unit = isYear ? 'YR' : 'MO';
    final foreground = isSelected ? Colors.white : AppColors.primary;

    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: isSelected ? AppColors.primary : AppColors.tabActiveTint,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: foreground,
              height: 1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            unit,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: foreground.withValues(alpha: isSelected ? 0.85 : 0.72),
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}

class _RadioMark extends StatelessWidget {
  const _RadioMark({required this.isSelected});

  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isSelected ? AppColors.primary : AppColors.chipBorder,
          width: isSelected ? 6 : 1.5,
        ),
        color: AppColors.surface,
      ),
    );
  }
}

class _WhySubscribeCard extends StatelessWidget {
  const _WhySubscribeCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      decoration: BoxDecoration(
        color: AppColors.tabActiveTint,
        borderRadius: AppRadius.lgBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Why Subscribe?',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          const Row(
            children: [
              Expanded(
                child: _Benefit(
                  icon: LucideIcons.keyRound,
                  label: 'Unlock the software',
                ),
              ),
              Expanded(
                child: _Benefit(
                  icon: LucideIcons.receipt,
                  label: 'Bill, stock & parties',
                ),
              ),
              Expanded(
                child: _Benefit(
                  icon: LucideIcons.headset,
                  label: 'Get help when you need it',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Benefit extends StatelessWidget {
  const _Benefit({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: AppColors.primary, size: 22),
        const SizedBox(height: AppSpacing.sm),
        Text(
          label,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
            height: 1.25,
          ),
        ),
      ],
    );
  }
}

class _DurationSelector extends StatelessWidget {
  const _DurationSelector({
    required this.selected,
    required this.onChanged,
  });

  final PlanDuration selected;
  final ValueChanged<PlanDuration> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final duration in PlanDuration.values) ...[
          Expanded(
            child: _DurationChip(
              label: duration.label,
              isSelected: selected == duration,
              onTap: () => onChanged(duration),
            ),
          ),
          if (duration != PlanDuration.values.last)
            const SizedBox(width: AppSpacing.sm),
        ],
      ],
    );
  }
}

class _DurationChip extends StatelessWidget {
  const _DurationChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOut,
      decoration: BoxDecoration(
        color: isSelected ? const Color(0xFFFFF8FB) : AppColors.surface,
        borderRadius: AppRadius.lgBorder,
        border: Border.all(
          color: isSelected ? const Color(0xFFE91E63) : const Color(0xFFE0E0E0),
          width: isSelected ? 1.5 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.lgBorder,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: isSelected
                    ? const Color(0xFFE91E63)
                    : AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StickyPlanCta extends StatelessWidget {
  const _StickyPlanCta({
    required this.label,
    required this.subtitle,
    required this.onPressed,
    this.trailingArrow = false,
    this.captionStyle,
  });

  final String label;
  final String subtitle;

  /// Null renders the button disabled.
  final VoidCallback? onPressed;
  final bool trailingArrow;
  final TextStyle? captionStyle;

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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onPressed,
                style: FilledButton.styleFrom(
                  backgroundColor: trailingArrow
                      ? AppColors.primary
                      : AppColors.error,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (trailingArrow) ...[
                      const SizedBox(width: AppSpacing.sm),
                      const Icon(LucideIcons.arrowRight, size: 18),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: (captionStyle ?? Theme.of(context).textTheme.bodySmall)
                  ?.copyWith(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
