import 'dart:async';
import 'dart:math' as math;

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';
import 'package:billing_baba/features/plans_pricing/presentation/desktop/widgets/cancel_subscription_dialog.dart';
import 'package:billing_baba/features/plans_pricing/presentation/desktop/widgets/purchase_history_dialog.dart';
import 'package:billing_baba/features/subscription/application/current_subscription_provider.dart';
import 'package:billing_baba/features/subscription/application/plans_pricing_view_provider.dart';
import 'package:billing_baba/features/subscription/application/subscription_error_mapper.dart';
import 'package:billing_baba/features/subscription/application/subscription_service_provider.dart';
import 'package:billing_baba/features/subscription/application/plans_pricing_mapper.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/shared/sales_action_menu_button.dart';
import 'package:billing_baba/features/subscription/domain/models/subscription_plan.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Billing Baba Pro catalog — split feature list + plan selector (desktop).
class ProCatalogPlansPricingView extends ConsumerStatefulWidget {
  const ProCatalogPlansPricingView({
    required this.catalogPlans,
    required this.onSubscribe,
    super.key,
  });

  final List<SubscriptionPlan> catalogPlans;
  final Future<void> Function(SubscriptionPlan plan) onSubscribe;

  @override
  ConsumerState<ProCatalogPlansPricingView> createState() =>
      _ProCatalogPlansPricingViewState();
}

class _ProCatalogPlansPricingViewState
    extends ConsumerState<ProCatalogPlansPricingView> {
  static final _currency = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  static final _dateFormat = DateFormat('d MMM yyyy');

  late List<SubscriptionPlan> _sortedPlans;
  late SubscriptionPlan _selectedPlan;
  bool _alignedPlanWithSubscription = false;

  @override
  void initState() {
    super.initState();
    _sortedPlans = [...widget.catalogPlans]
      ..sort((a, b) => a.durationDays.compareTo(b.durationDays));
    _selectedPlan = _sortedPlans.last;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _alignSelectedPlanWithActiveSubscription();
    });
  }

  void _alignSelectedPlanWithActiveSubscription() {
    if (_alignedPlanWithSubscription) return;
    final current = ref.read(currentSubscriptionStateProvider).asData?.value;
    if (current == null || !current.hasActivePlan) return;

    final purchased = current.purchaseDate;
    final expires = current.expiresAt ?? current.renewalDate;
    if (expires == null && current.remainingDays == null) return;

    final int targetDays = purchased != null && expires != null
        ? expires.difference(purchased).inDays
        : (current.remainingDays ?? _sortedPlans.last.durationDays);

    SubscriptionPlan? best;
    var bestDelta = 1 << 30;
    for (final plan in _sortedPlans) {
      final int delta = (plan.durationDays - targetDays).abs();
      if (delta < bestDelta) {
        bestDelta = delta;
        best = plan;
      }
    }

    if (best == null || !mounted) return;
    _alignedPlanWithSubscription = true;
    setState(() => _selectedPlan = best!);
  }

  @override
  void didUpdateWidget(covariant ProCatalogPlansPricingView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.catalogPlans != widget.catalogPlans) {
      _sortedPlans = [...widget.catalogPlans]
        ..sort((a, b) => a.durationDays.compareTo(b.durationDays));
      if (!_sortedPlans.any((p) => p.id == _selectedPlan.id)) {
        _selectedPlan = _sortedPlans.last;
      }
    }
  }

  SubscriptionPlan get _bestValuePlan {
    var best = _sortedPlans.first;
    var bestDiscount = 0;
    for (final plan in _sortedPlans) {
      final discount = ProTierPricing.compute(
        plan,
        _sortedPlans,
      ).discountPercent;
      if (discount > bestDiscount) {
        bestDiscount = discount;
        best = plan;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(currentSubscriptionStateProvider);
    if (!_alignedPlanWithSubscription) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _alignSelectedPlanWithActiveSubscription();
      });
    }

    final entitlements = ref.watch(accountEntitlementsProvider);
    final pricing = ProTierPricing.compute(_selectedPlan, _sortedPlans);
    final bestValue = _bestValuePlan;
    final stacked = MediaQuery.sizeOf(context).width < 960;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PageHeader(
            onShowHistory: () => showPurchaseHistoryDialog(context, ref),
          ),
          const SizedBox(height: AppSpacing.sm),
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppRadius.cardBorder,
                border: Border.all(color: AppColors.divider),
                boxShadow: AppShadows.card,
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _CatalogHeader(),
                    const SizedBox(height: AppSpacing.md),
                    Expanded(
                      child: stacked
                          ? Column(
                              children: [
                                const Flexible(
                                  flex: 5,
                                  child: _ProductFeatureList(),
                                ),
                                const SizedBox(height: AppSpacing.md),
                                Flexible(
                                  flex: 4,
                                  child: _PricingPanel(
                                    plans: _sortedPlans,
                                    selected: _selectedPlan,
                                    bestValuePlan: bestValue,
                                    pricing: pricing,
                                    entitlements: entitlements,
                                    onSelect: (plan) =>
                                        setState(() => _selectedPlan = plan),
                                    onSubscribe: () =>
                                        widget.onSubscribe(_selectedPlan),
                                  ),
                                ),
                              ],
                            )
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Expanded(
                                  flex: 5,
                                  child: _ProductFeatureList(),
                                ),
                                const SizedBox(width: AppSpacing.lg),
                                Expanded(
                                  flex: 6,
                                  child: _PricingPanel(
                                    plans: _sortedPlans,
                                    selected: _selectedPlan,
                                    bestValuePlan: bestValue,
                                    pricing: pricing,
                                    entitlements: entitlements,
                                    onSelect: (plan) =>
                                        setState(() => _selectedPlan = plan),
                                    onSubscribe: () =>
                                        widget.onSubscribe(_selectedPlan),
                                  ),
                                ),
                              ],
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

class _CatalogHeader extends StatelessWidget {
  const _CatalogHeader();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'All-in-One Business Management Software',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
            color: AppColors.textPrimary,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Billing, inventory, POS and more — everything you need to run '
          'and grow your business.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            height: 1.4,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        const _TrustChipRow(),
      ],
    );
  }
}

class _TrustChipRow extends StatelessWidget {
  const _TrustChipRow();

  static const _labels = [
    'GST ready',
    'Offline first',
    'Cloud sync',
    'Dedicated support',
  ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final label in _labels)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.14),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  LucideIcons.check,
                  size: 12,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PageHeader extends StatelessWidget {
  const _PageHeader({required this.onShowHistory});

  final VoidCallback onShowHistory;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Expanded(
          child: Text(
            'Plans & Pricing',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
        ),
        SalesActionMenuButton(
          useRootOverlay: true,
          menuMinWidth: 200,
          menuAlignment: AlignmentDirectional.topEnd,
          iconButtonConstraints: const BoxConstraints.tightFor(
            width: 40,
            height: 40,
          ),
          tooltip: 'More options',
          items: [
            SalesActionMenuItem(
              label: 'Purchase history',
              onSelected: () async => onShowHistory(),
            ),
          ],
        ),
      ],
    );
  }
}

class _ProductFeatureList extends StatelessWidget {
  const _ProductFeatureList();

  static const _items = [
    _FeatureRowData(
      color: Color(0xFF6338E0),
      icon: LucideIcons.receipt,
      title: 'Complete Billing Software',
      description:
          'Create invoices, manage inventory, GST and more — all in one place.',
    ),
    _FeatureRowData(
      color: Color(0xFF0EA5E9),
      icon: LucideIcons.users,
      title: 'CRM Software & Support',
      description:
          'Manage parties, customers and relationships with expert support.',
    ),
    _FeatureRowData(
      color: Color(0xFFF97316),
      icon: LucideIcons.store,
      title: 'POS Billing Software',
      description: 'Fast and reliable point-of-sale billing for your store.',
    ),
    _FeatureRowData(
      color: Color(0xFFEC4899),
      icon: LucideIcons.sparkles,
      title: 'Personalised Experience',
      description: 'Setup and workflow tailored to your business needs.',
    ),
    _FeatureRowData(
      color: Color(0xFF16A34A),
      icon: LucideIcons.headset,
      title: 'Support & Quick Resolutions',
      description: 'Get dedicated support and fast issue resolution.',
    ),
    _FeatureRowData(
      color: Color(0xFF8B5CF6),
      icon: LucideIcons.layoutGrid,
      title: 'Easy & Modern UI',
      description:
          'A clean, simple and easy-to-use interface for you and your team.',
    ),
  ];

  static const _footerItems = [
    (LucideIcons.monitorSmartphone, 'Multi-Device'),
    (LucideIcons.userPlus, 'Multi-Person Login'),
    (LucideIcons.ellipsis, 'And Much More'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.lg,
        AppSpacing.xl,
        AppSpacing.lg,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.cardBorder,
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Everything included',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'PRO',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Expanded(
            child: Column(
              children: [
                for (final (i, item) in _items.indexed) ...[
                  if (i > 0) const Divider(height: 1, color: AppColors.divider),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _FeatureRow(item: item),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final (icon, label) in _footerItems)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.chipBackground,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.chipBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 12, color: AppColors.textSecondary),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        label,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeatureRowData {
  const _FeatureRowData({
    required this.icon,
    required this.title,
    required this.description,
    required this.color,
  });

  final Color color;
  final IconData icon;
  final String title;
  final String description;
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({required this.item});

  final _FeatureRowData item;
  static const compact = false;

  @override
  Widget build(BuildContext context) {
    final iconSize = compact ? 34.0 : 40.0;
    final iconGlyph = compact ? 18.0 : 19.0;

    return Row(
      children: [
        Container(
          width: iconSize,
          height: iconSize,
          decoration: BoxDecoration(
            color: item.color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(item.icon, size: iconGlyph, color: item.color),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                item.title,
                style: TextStyle(
                  fontSize: compact ? 13 : 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              if (!compact) ...[
                const SizedBox(height: 2),
                Text(
                  item.description,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: AppColors.textSecondary,
                  ),
                ),
              ] else
                Text(
                  item.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.3,
                    color: AppColors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PricingPanel extends StatelessWidget {
  const _PricingPanel({
    required this.plans,
    required this.selected,
    required this.bestValuePlan,
    required this.pricing,
    required this.entitlements,
    required this.onSelect,
    required this.onSubscribe,
  });

  final List<SubscriptionPlan> plans;
  final SubscriptionPlan selected;
  final SubscriptionPlan bestValuePlan;
  final ProTierPricing pricing;
  final AccountEntitlements? entitlements;
  final ValueChanged<SubscriptionPlan> onSelect;
  final VoidCallback onSubscribe;

  @override
  Widget build(BuildContext context) {
    final periodLabel = PlansPricingMapper.billingPeriodLabel(selected);
    final periodSuffix = _periodPriceSuffix(selected);
    final isLicensed = entitlements?.licensed ?? false;
    final ctaLabel = isLicensed
        ? 'Advance Renewal →'
        : 'Get Started with $periodLabel Plan →';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Expanded(child: _HeroPreview()),
        const SizedBox(height: AppSpacing.md),
        _PlanPeriodTabs(
          plans: plans,
          selected: selected,
          bestValuePlan: bestValuePlan,
          onSelect: onSelect,
        ),
        const SizedBox(height: AppSpacing.md),
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.cardBorder,
            border: Border.all(color: AppColors.divider),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0D101828),
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _PricingSummaryCard(
                pricing: pricing,
                periodSuffix: periodSuffix,
              ),
              const SizedBox(height: AppSpacing.md),
              const _PlanIncludedStrip(),
              const SizedBox(height: AppSpacing.md),
              if (isLicensed) ...[
                _ActivePlanExpiryBanner(entitlements: entitlements!),
                const SizedBox(height: AppSpacing.md),
              ],
              _GradientCta(label: ctaLabel, onPressed: onSubscribe),
              const SizedBox(height: AppSpacing.md),
              const _CheckoutAssuranceRow(),
            ],
          ),
        ),
      ],
    );
  }

  static String _periodPriceSuffix(SubscriptionPlan plan) {
    return switch (plan.durationDays) {
      >= 365 => '/ year',
      >= 180 => '/ 6 months',
      >= 90 => '/ 3 months',
      >= 30 => '/ month',
      _ => 'for ${plan.durationDays} days',
    };
  }
}

class _ActivePlanExpiryBanner extends ConsumerStatefulWidget {
  const _ActivePlanExpiryBanner({required this.entitlements});

  final AccountEntitlements entitlements;

  @override
  ConsumerState<_ActivePlanExpiryBanner> createState() =>
      _ActivePlanExpiryBannerState();
}

class _ActivePlanExpiryBannerState
    extends ConsumerState<_ActivePlanExpiryBanner> {
  bool _hovering = false;
  bool _cancelling = false;

  AccountEntitlements get entitlements => widget.entitlements;

  bool get _isCancelled => entitlements.status == 'cancelled';

  bool get _canCancel {
    final role = ref.read(authProvider).session?.user.role;
    return !_isCancelled &&
        !entitlements.isManagedByApple &&
        role == 'owner' &&
        !_cancelling;
  }

  Future<void> _onCancelPressed() async {
    final expiresAt = entitlements.expiresAt;
    final expiryLabel = expiresAt == null
        ? null
        : _ProCatalogPlansPricingViewState._dateFormat.format(
            DateTime.parse(expiresAt).toLocal(),
          );
    final confirmed = await showCancelSubscriptionDialog(
      context,
      remainingDays: entitlements.remainingDays,
      expiresOnLabel: expiryLabel,
    );
    if (!confirmed || !mounted) return;

    setState(() => _cancelling = true);
    try {
      final service = await ref.read(subscriptionServiceProvider.future);
      await service.cancelSubscription();
      await ref.read(accountEntitlementsProvider.notifier).refresh();
      await ref
          .read(currentSubscriptionStateProvider.notifier)
          .reload(
            showLoading: false,
          );
      unawaited(ref.read(plansPricingViewProvider.notifier).reload());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Subscription cancelled. Pro features are now disabled. '
            'No refund was issued.',
          ),
        ),
      );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(SubscriptionErrorMapper.messageFor(error)),
        ),
      );
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final expiresAt = entitlements.expiresAt;
    final remainingDays = entitlements.remainingDays;
    final expiryLabel = expiresAt == null
        ? null
        : _ProCatalogPlansPricingViewState._dateFormat.format(
            DateTime.parse(expiresAt).toLocal(),
          );

    final title = _isCancelled ? 'Pro is cancelled' : 'Pro is active';

    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadius.mdBorder,
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _isCancelled
                    ? AppColors.warningSoft
                    : AppColors.primary.withValues(alpha: 0.12),
              ),
              child: Icon(
                _isCancelled ? LucideIcons.clock : LucideIcons.badgeCheck,
                size: 18,
                color: _isCancelled ? AppColors.warning : AppColors.primary,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isCancelled
                        ? (expiryLabel == null
                              ? 'Your access will end when the current period ends.'
                              : 'You can use Billing Baba until $expiryLabel.')
                        : expiryLabel == null
                        ? 'Renew anytime to extend your subscription.'
                        : remainingDays != null && remainingDays <= 7
                        ? 'Expires on $expiryLabel ($remainingDays days left)'
                        : 'Your plan expires on $expiryLabel',
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (entitlements.isManagedByApple)
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        'Managed through Apple. To change or cancel it, open '
                        'Settings > Subscriptions on your iPhone or iPad.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_canCancel) ...[
              const SizedBox(width: AppSpacing.sm),
              Opacity(
                opacity: _hovering ? 1 : 0,
                child: IgnorePointer(
                  ignoring: !_hovering,
                  child: OutlinedButton(
                    onPressed: _cancelling ? null : _onCancelPressed,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      backgroundColor: AppColors.error.withValues(alpha: 0.12),
                      side: const BorderSide(
                        color: AppColors.error,
                        width: 1.5,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      minimumSize: const Size(0, 40),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: _cancelling
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text(
                            'Cancel subscription',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _GradientCta extends StatefulWidget {
  const _GradientCta({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  State<_GradientCta> createState() => _GradientCtaState();
}

class _GradientCtaState extends State<_GradientCta> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(999);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 50,
        decoration: BoxDecoration(
          borderRadius: radius,
          color: _hover ? const Color(0xFF5530C9) : AppColors.primary,
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: _hover ? 0.30 : 0.18),
              blurRadius: _hover ? 18 : 10,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: widget.onPressed,
            child: Center(
              child: Text(
                widget.label,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PricingSummaryCard extends StatelessWidget {
  const _PricingSummaryCard({
    required this.pricing,
    required this.periodSuffix,
  });

  final ProTierPricing pricing;
  final String periodSuffix;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.zero,
      child: SizedBox(
        height: 92,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (pricing.showOriginal)
              SizedBox(
                height: 20,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${_ProCatalogPlansPricingViewState._currency.format(pricing.originalAmount)} $periodSuffix',
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.2,
                      color: AppColors.textSecondary,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                ),
              ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_ProCatalogPlansPricingViewState._currency.format(pricing.amount)} $periodSuffix',
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          'Just ${_ProCatalogPlansPricingViewState._currency.format(pricing.perMonth)} / month',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (pricing.discountPercent > 0)
                    Align(
                      alignment: Alignment.centerRight,
                      child: _SavingsPill(
                        savedAmount: pricing.originalAmount - pricing.amount,
                        discountPercent: pricing.discountPercent,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanIncludedStrip extends StatelessWidget {
  const _PlanIncludedStrip();

  static const _items = [
    'Full software access',
    'Dedicated support',
    'Regular updates',
    'GST & invoicing',
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.mdBorder,
        border: Border.all(color: AppColors.divider),
      ),
      child: Wrap(
        spacing: AppSpacing.lg,
        runSpacing: AppSpacing.sm,
        alignment: WrapAlignment.spaceAround,
        children: [
          for (final item in _items)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: AppColors.success,
                ),
                const SizedBox(width: 6),
                Text(
                  item,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _CheckoutAssuranceRow extends StatelessWidget {
  const _CheckoutAssuranceRow();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: const [
        _AssuranceChip(
          icon: LucideIcons.shieldCheck,
          label: 'Secure checkout',
        ),
        SizedBox(width: AppSpacing.md),
        _AssuranceChip(
          icon: LucideIcons.receipt,
          label: 'GST invoice',
        ),
        SizedBox(width: AppSpacing.md),
        _AssuranceChip(
          icon: LucideIcons.refreshCw,
          label: 'Cloud backup',
        ),
      ],
    );
  }
}

class _AssuranceChip extends StatelessWidget {
  const _AssuranceChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.textSecondary),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _HeroPreview extends StatelessWidget {
  const _HeroPreview();

  static const _verticalPadding = EdgeInsets.fromLTRB(
    AppSpacing.md,
    12,
    AppSpacing.md,
    10,
  );
  static const _logoSize = 40.0;
  static const _taglineGap = 6.0;
  static const double _tilesGap = AppSpacing.sm;

  static const _titleStyle = TextStyle(
    fontSize: 19,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );
  static const _taglineStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );
  static const _subtitleStyle = TextStyle(
    fontSize: 13,
    color: AppColors.textSecondary,
  );

  @override
  Widget build(BuildContext context) {
    // The hero sits in an Expanded inside _PricingPanel, so it only gets the
    // height left after the plan tabs and pricing card (which grows when the
    // "Pro is active" banner shows). Rather than overflow, measure what each
    // piece of copy needs at the current text scale and drop the
    // lowest-priority pieces (device tiles → subtitle → tagline) until the
    // rest fits. If not even the logo row fits, the card is omitted.
    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = _HeroLayout.resolve(context, constraints.maxHeight);
        if (layout == null) return const SizedBox.shrink();
        return _buildCard(layout);
      },
    );
  }

  Widget _buildCard(_HeroLayout layout) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFF7F8FA),
        borderRadius: AppRadius.cardBorder,
        border: Border.all(color: AppColors.divider),
      ),
      child: ClipRRect(
        borderRadius: AppRadius.cardBorder,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 3,
              child: Padding(
                padding: _verticalPadding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: layout.showTiles
                      ? MainAxisAlignment.start
                      : MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Image.asset(
                          'assets/images/logo.png',
                          width: _logoSize,
                          height: _logoSize,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        const Flexible(
                          child: Text(
                            'Billing Baba',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _titleStyle,
                          ),
                        ),
                      ],
                    ),
                    if (layout.showTagline) ...[
                      const SizedBox(height: _taglineGap),
                      const Text(
                        'Works on every device',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _taglineStyle,
                      ),
                    ],
                    if (layout.showSubtitle)
                      const Text(
                        'One subscription — sync across your team.',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _subtitleStyle,
                      ),
                    if (layout.showTiles) ...[
                      const Spacer(),
                      const SizedBox(height: _tilesGap),
                      const Row(
                        children: [
                          Expanded(
                            child: _DevicePlatformTile(
                              icon: LucideIcons.laptop,
                              label: 'Desktop',
                            ),
                          ),
                          SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: _DevicePlatformTile(
                              icon: LucideIcons.tablet,
                              label: 'Tablet',
                            ),
                          ),
                          SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: _DevicePlatformTile(
                              icon: LucideIcons.smartphone,
                              label: 'Mobile',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: AppRadius.cardBorder,
                    border: Border.all(
                      color: AppColors.divider.withValues(alpha: 0.8),
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: AppRadius.cardBorder,
                    child: Image.asset(
                      'assets/images/login.png',
                      fit: BoxFit.cover,
                      alignment: const Alignment(0.85, 0.5),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DevicePlatformTile extends StatelessWidget {
  const _DevicePlatformTile({required this.icon, required this.label});

  final IconData icon;
  final String label;

  static const verticalPadding = 10.0;
  static const borderWidth = 1.0;
  static const iconSize = 18.0;
  static const labelStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 6,
        vertical: verticalPadding,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.mdBorder,
        // Default width is 1px; keep [borderWidth] in sync if this changes.
        border: Border.all(color: AppColors.chipBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: iconSize, color: AppColors.primary),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: labelStyle,
            ),
          ),
        ],
      ),
    );
  }
}

/// Which optional parts of [_HeroPreview] fit in the height it is given.
///
/// Heights are measured with the ambient text style and text scaler, so the
/// decision follows font, platform and accessibility text size instead of
/// hard-coded pixel breakpoints.
class _HeroLayout {
  const _HeroLayout({
    required this.showTagline,
    required this.showSubtitle,
    required this.showTiles,
  });

  final bool showTagline;
  final bool showSubtitle;
  final bool showTiles;

  /// Returns null when not even the logo row fits.
  static _HeroLayout? resolve(BuildContext context, double maxHeight) {
    if (!maxHeight.isFinite) {
      return const _HeroLayout(
        showTagline: true,
        showSubtitle: true,
        showTiles: true,
      );
    }

    final baseStyle = DefaultTextStyle.of(context).style;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);

    double lineHeight(TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: 'Ag', style: baseStyle.merge(style)),
        textScaler: scaler,
        textDirection: direction,
        maxLines: 1,
      )..layout();
      final height = painter.height;
      painter.dispose();
      return height.ceilToDouble();
    }

    const padding = _HeroPreview._verticalPadding;
    // The hero card's own 1px border sits outside the padded column.
    const chrome = 2.0;

    final header = math.max(
      _HeroPreview._logoSize,
      lineHeight(_HeroPreview._titleStyle),
    );
    final tagline =
        _HeroPreview._taglineGap + lineHeight(_HeroPreview._taglineStyle);
    final subtitle = lineHeight(_HeroPreview._subtitleStyle);
    final tiles =
        _HeroPreview._tilesGap +
        2 *
            (_DevicePlatformTile.verticalPadding +
                _DevicePlatformTile.borderWidth) +
        math.max(
          _DevicePlatformTile.iconSize,
          lineHeight(_DevicePlatformTile.labelStyle),
        );

    var used = padding.vertical + chrome + header;
    if (used > maxHeight) return null;

    // Add optional pieces in priority order; stop at the first that doesn't
    // fit so lower-priority content never shows while higher-priority is cut.
    final showTagline = used + tagline <= maxHeight;
    if (showTagline) used += tagline;
    final showSubtitle = showTagline && used + subtitle <= maxHeight;
    if (showSubtitle) used += subtitle;
    final showTiles = showSubtitle && used + tiles <= maxHeight;

    return _HeroLayout(
      showTagline: showTagline,
      showSubtitle: showSubtitle,
      showTiles: showTiles,
    );
  }
}

class _PlanPeriodTabs extends StatelessWidget {
  const _PlanPeriodTabs({
    required this.plans,
    required this.selected,
    required this.bestValuePlan,
    required this.onSelect,
  });

  final List<SubscriptionPlan> plans;
  final SubscriptionPlan selected;
  final SubscriptionPlan bestValuePlan;
  final ValueChanged<SubscriptionPlan> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.chipBackground,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.chipBorder),
      ),
      child: Row(
        children: [
          for (var i = 0; i < plans.length; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            Expanded(
              child: _PlanPeriodPill(
                plan: plans[i],
                selected: plans[i].id == selected.id,
                isBestValue: plans[i].id == bestValuePlan.id,
                discountPercent: ProTierPricing.compute(
                  plans[i],
                  plans,
                ).discountPercent,
                onTap: () => onSelect(plans[i]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PlanPeriodPill extends StatelessWidget {
  const _PlanPeriodPill({
    required this.plan,
    required this.selected,
    required this.isBestValue,
    required this.discountPercent,
    required this.onTap,
  });

  final SubscriptionPlan plan;
  final bool selected;
  final bool isBestValue;
  final int discountPercent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = PlansPricingMapper.billingPeriodLabel(plan);
    final fg = selected ? Colors.white : AppColors.textPrimary;
    final offBadgeBg = selected ? Colors.white : const Color(0xFF43A047);
    final offBadgeFg = selected ? AppColors.primary : Colors.white;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.22),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                    if (isBestValue) ...[
                      const SizedBox(width: 3),
                      Icon(
                        LucideIcons.star,
                        size: 12,
                        color: selected ? Colors.white : AppColors.primary,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 4),
              if (discountPercent > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: offBadgeBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$discountPercent% OFF',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      color: offBadgeFg,
                    ),
                  ),
                )
              else
                const SizedBox(height: 13),
            ],
          ),
        ),
      ),
    );
  }
}

class _SavingsPill extends StatelessWidget {
  const _SavingsPill({
    required this.savedAmount,
    required this.discountPercent,
  });

  final double savedAmount;
  final int discountPercent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.successSoft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.35)),
      ),
      child: Text(
        'You save '
        '${_ProCatalogPlansPricingViewState._currency.format(savedAmount)} '
        '($discountPercent% off)',
        maxLines: 1,
        softWrap: false,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          height: 1.2,
          color: AppColors.success,
        ),
      ),
    );
  }
}

class ProTierPricing {
  const ProTierPricing({
    required this.amount,
    required this.originalAmount,
    required this.discountPercent,
    required this.perMonth,
  });

  final double amount;
  final double originalAmount;
  final int discountPercent;
  final double perMonth;

  bool get showOriginal => discountPercent > 0 && originalAmount > amount;

  static double _monthlyBaseline(List<SubscriptionPlan> plans) {
    final shortest = plans.reduce(
      (a, b) => a.durationDays <= b.durationDays ? a : b,
    );
    return shortest.amount / (shortest.durationDays / 30.0);
  }

  static ProTierPricing compute(
    SubscriptionPlan plan,
    List<SubscriptionPlan> all,
  ) {
    final monthlyRate = _monthlyBaseline(all);
    final months = plan.durationDays / 30.0;
    final perMonth = plan.amount / months;
    final originalAmount = monthlyRate * months;
    final discountPercent = originalAmount > plan.amount
        ? (((originalAmount - plan.amount) / originalAmount) * 100).round()
        : 0;

    return ProTierPricing(
      amount: plan.amount,
      originalAmount: originalAmount,
      discountPercent: discountPercent,
      perMonth: perMonth,
    );
  }
}
