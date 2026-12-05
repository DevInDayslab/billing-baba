import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/referral/presentation/referral_code_section.dart';
import 'package:billing_baba/features/subscription/application/create_order_provider.dart';
import 'package:billing_baba/features/subscription/application/subscription_checkout_flow.dart';
import 'package:billing_baba/features/subscription/application/subscription_error_mapper.dart';
import 'package:billing_baba/features/subscription/application/subscription_server_pricing.dart';
import 'package:billing_baba/features/subscription/application/subscription_service_provider.dart';
import 'package:billing_baba/features/subscription/application/subscription_service_types.dart';
import 'package:billing_baba/features/subscription/domain/models/subscription_plan_type.dart';
import 'package:billing_baba/features/subscription/presentation/desktop/review_order_summary_input.dart';
import 'package:billing_baba/features/subscription/presentation/mobile/widgets/coupon_input_section.dart';
import 'package:billing_baba/shared/utils/validators.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _orderSummaryTint = Color(0xFFF5F3FF);
const _orderSummaryTintBorder = Color(0xFFE8E0FF);
const _orderSummaryIconBg = Color(0xFFEDE7F6);
const _orderSummaryIconColor = Color(0xFF5E35B1);

/// Shows the Vyapar-style Review Order Summary before payment.
Future<void> showReviewOrderSummaryDialog(
  BuildContext context,
  WidgetRef ref, {
  required ReviewOrderSummaryInput input,
  VoidCallback? onBack,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: ReviewOrderSummaryDialog(
        input: input,
        onBack: onBack ?? () => Navigator.of(dialogContext).pop(),
        onCompletePurchase: (couponCode) async {
          final rootNavigator = Navigator.of(
            dialogContext,
            rootNavigator: true,
          );

          // Kick off order creation but open checkout immediately so Razorpay
          // runs inside a dialog that is already on screen after the user tap.
          final controller = ref.read(createOrderControllerProvider.notifier);
          final orderFuture = input.catalogPlanId != null
              ? controller.createOrder(
                  planId: input.catalogPlanId!,
                  couponCode: couponCode,
                )
              : controller.createOrderForPlanType(
                  input.planType,
                  couponCode: couponCode,
                );

          Navigator.of(dialogContext).pop();
          if (!rootNavigator.mounted) return;

          await SubscriptionCheckoutFlow.start(
            rootNavigator.context,
            ref,
            orderFuture: orderFuture,
            planType: input.planType,
          );
        },
      ),
    ),
  );
}

class ReviewOrderSummaryDialog extends ConsumerStatefulWidget {
  const ReviewOrderSummaryDialog({
    required this.input,
    required this.onBack,
    required this.onCompletePurchase,
    super.key,
  });

  final ReviewOrderSummaryInput input;
  final VoidCallback onBack;
  final Future<void> Function(String? couponCode) onCompletePurchase;

  @override
  ConsumerState<ReviewOrderSummaryDialog> createState() =>
      _ReviewOrderSummaryDialogState();
}

class _ReviewOrderSummaryDialogState
    extends ConsumerState<ReviewOrderSummaryDialog> {
  static final _priceFormat = NumberFormat('#,##0.##', 'en_IN');
  var _isPurchasing = false;
  var _contactHydrated = false;
  String? _couponCode;

  /// GST-inclusive rupees confirmed by the server for [_couponCode].
  var _couponDiscount = 0.0;
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _gstinController = TextEditingController();

  String _formatPrice(double price) => '₹${_priceFormat.format(price)}';

  bool get _isContactValid {
    final email = _emailController.text.trim();
    final phone = _phoneController.text.trim();
    if (email.isEmpty || phone.isEmpty) return false;
    return Validators.email(email) == null &&
        Validators.requiredPhone(phone) == null;
  }

  InputDecoration _fieldDecoration({
    required String hintText,
    bool focused = false,
  }) {
    final borderColor = focused ? AppColors.primary : AppColors.divider;
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(
        fontSize: 13,
        color: AppColors.textSecondary,
      ),
      filled: true,
      fillColor: AppColors.surface,
      border: OutlineInputBorder(
        borderRadius: AppRadius.mdBorder,
        borderSide: BorderSide(color: borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.mdBorder,
        borderSide: BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.mdBorder,
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 12,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    void onContactChanged() {
      if (mounted) setState(() {});
    }

    _emailController.addListener(onContactChanged);
    _phoneController.addListener(onContactChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_contactHydrated) return;
    _contactHydrated = true;

    final auth = ref.read(authProvider);
    final userPhone = auth.session?.user.phone ?? auth.phone;
    _phoneController.text = Validators.sanitizePhoneInput(userPhone);

    final business = ref.read(businessProfileProvider).value;
    final businessEmail = business?.email?.trim();
    if (businessEmail != null && businessEmail.isNotEmpty) {
      _emailController.text = businessEmail;
    }

    unawaited(_hydrateContactFromCache());
  }

  Future<void> _hydrateContactFromCache() async {
    try {
      final service = await ref.read(businessServiceProvider.future);
      final cached = await service.readCachedProfile();
      if (!mounted) return;

      if (_emailController.text.trim().isEmpty) {
        final accountEmail = cached?.email?.trim();
        if (accountEmail != null && accountEmail.isNotEmpty) {
          _emailController.text = accountEmail;
        }
      }

      final businessProfile = await service.readCachedBusinessProfile();
      if (!mounted) return;

      if (_emailController.text.trim().isEmpty) {
        final businessEmail = businessProfile?.email?.trim();
        if (businessEmail != null && businessEmail.isNotEmpty) {
          _emailController.text = businessEmail;
        }
      }

      final cachedPhone = (businessProfile?.phone ?? cached?.phone ?? '')
          .trim();
      if (cachedPhone.isNotEmpty) {
        _phoneController.text = Validators.sanitizePhoneInput(cachedPhone);
      }
      setState(() {});
    } on Object {
      // Keep session phone; user can enter email manually.
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _phoneController.dispose();
    _gstinController.dispose();
    super.dispose();
  }

  Future<void> _saveContactIfNeeded() async {
    final email = _emailController.text.trim();
    final phone = Validators.normalizeIndianPhone(_phoneController.text.trim());
    if (phone == null) {
      throw StateError('Invalid phone');
    }

    await ref.read(authProvider.notifier).refreshAccessToken();
    final accessToken = ref.read(authProvider).session?.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      throw StateError('Not signed in');
    }

    await ref
        .read(authRepositoryProvider)
        .updateAccountContact(
          accessToken: accessToken,
          email: email,
          phone: phone,
        );
  }

  /// Returns an error message, or null once the coupon is applied. The server
  /// decides validity and amount; offline we just say so and let the user
  /// continue without a coupon.
  Future<String?> _applyCoupon(String code) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty) return 'Enter a coupon code.';
    try {
      final service = await ref.read(subscriptionServiceProvider.future);
      var planId = widget.input.catalogPlanId;
      if (planId == null || planId.isEmpty) {
        final plans = await service.getPlans();
        planId = SubscriptionServerPricing.planFor(
          plans,
          widget.input.planType,
        )?.id;
      }
      if (planId == null) return 'Selected plan is not available.';

      final preview = await service.validateCoupon(
        planId: planId,
        code: trimmed,
      );
      if (!preview.isValid) {
        return preview.message ?? 'This coupon cannot be applied.';
      }
      if (!mounted) return null;
      setState(() {
        _couponCode = preview.code;
        _couponDiscount = preview.discountAmount;
      });
      return null;
    } on Object catch (error) {
      if (error is SubscriptionValidationException ||
          error is SubscriptionUnavailableException) {
        return SubscriptionErrorMapper.messageFor(error);
      }
      return 'Could not check the coupon. Check your connection, or continue without one.';
    }
  }

  void _removeCoupon() {
    setState(() {
      _couponCode = null;
      _couponDiscount = 0;
    });
  }

  Future<void> _handleCompletePurchase() async {
    if (_isPurchasing || !_isContactValid) return;
    setState(() => _isPurchasing = true);
    try {
      await _saveContactIfNeeded();
      await widget.onCompletePurchase(_couponCode);
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(SubscriptionErrorMapper.messageFor(error)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isPurchasing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final input = widget.input;
    final isGold = input.planType == SubscriptionPlanType.gold;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 920, maxHeight: 720),
      child: Material(
        color: AppColors.surface,
        borderRadius: AppRadius.lgBorder,
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _DialogHeader(
              onBack: widget.onBack,
              onClose: () => Navigator.of(context).pop(),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SelectedPlanCard(input: input, isGold: isGold),
                    const SizedBox(height: AppSpacing.lg),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _ContactDetailsSection(
                            emailController: _emailController,
                            phoneController: _phoneController,
                            gstinController: _gstinController,
                            buildFieldDecoration: _fieldDecoration,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.lg),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _PriceDetailsSection(
                                input: input,
                                formatPrice: _formatPrice,
                                couponCode: _couponCode,
                                couponDiscount: _couponDiscount,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              CouponInputSection(
                                appliedCouponCode: _couponCode,
                                onApply: _applyCoupon,
                                onRemove: _removeCoupon,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              const ReferralCodeSection(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: _isPurchasing || !_isContactValid
                      ? null
                      : _handleCompletePurchase,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    disabledBackgroundColor: AppColors.primary.withValues(
                      alpha: 0.45,
                    ),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  child: _isPurchasing
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'Complete Purchase',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(width: 6),
                            Icon(Icons.arrow_forward, size: 18),
                          ],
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

class _DialogHeader extends StatelessWidget {
  const _DialogHeader({
    required this.onBack,
    required this.onClose,
  });

  final VoidCallback onBack;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xs,
        AppSpacing.sm,
        AppSpacing.xs,
        AppSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconButton(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back, color: AppColors.textSecondary),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Review Order Summary',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Confirm your plan, details and complete the purchase.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.35,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onClose,
            icon: const Icon(Icons.close, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _SelectedPlanCard extends StatelessWidget {
  const _SelectedPlanCard({
    required this.input,
    required this.isGold,
  });

  final ReviewOrderSummaryInput input;
  final bool isGold;

  static const _goldTint = Color(0xFFFFF8E1);
  static const _goldIconBg = Color(0xFFFFF3E0);
  static const _goldIconColor = Color(0xFFE65100);

  List<String> get _featureChips {
    if (isGold) {
      return ['Billing', 'Inventory', 'Reports', 'Support'];
    }
    if (input.planType == SubscriptionPlanType.platinum) {
      return ['Billing Software', 'CRM', 'POS', 'Support', '+2'];
    }
    return ['Billing Software', 'CRM', 'POS', 'Support', '+2'];
  }

  @override
  Widget build(BuildContext context) {
    final tint = isGold ? _goldTint : _orderSummaryTint;
    final borderColor = isGold
        ? const Color(0xFFFFE0B2)
        : _orderSummaryTintBorder;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: AppRadius.mdBorder,
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: isGold ? _goldIconBg : _orderSummaryIconBg,
                        borderRadius: AppRadius.smBorder,
                      ),
                      child: Icon(
                        isGold ? Icons.change_history : LucideIcons.flag,
                        size: 22,
                        color: isGold ? _goldIconColor : _orderSummaryIconColor,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        input.planName,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final chip in _featureChips)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surface.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: AppColors.chipBorder.withValues(
                              alpha: 0.8,
                            ),
                          ),
                        ),
                        child: Text(
                          chip,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            flex: 4,
            child: Column(
              children: [
                _PlanMetaRow(
                  icon: LucideIcons.calendar,
                  label: 'Duration',
                  value: input.platformDurationLabel,
                ),
                const SizedBox(height: AppSpacing.sm),
                _PlanMetaRow(
                  icon: LucideIcons.badgeCheck,
                  label: 'License Type',
                  value: input.licenseType,
                ),
                const SizedBox(height: AppSpacing.sm),
                _PlanMetaRow(
                  icon: LucideIcons.monitorSmartphone,
                  label: 'Device Access',
                  value: '${input.deviceLimit} devices',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanMetaRow extends StatelessWidget {
  const _PlanMetaRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.textSecondary),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ContactDetailsSection extends StatelessWidget {
  const _ContactDetailsSection({
    required this.emailController,
    required this.phoneController,
    required this.gstinController,
    required this.buildFieldDecoration,
  });

  final TextEditingController emailController;
  final TextEditingController phoneController;
  final TextEditingController gstinController;
  final InputDecoration Function({
    required String hintText,
    bool focused,
  })
  buildFieldDecoration;

  @override
  Widget build(BuildContext context) {
    final emailEmpty = emailController.text.trim().isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionTitle(
          icon: LucideIcons.user,
          title: 'Contact Details',
        ),
        const SizedBox(height: AppSpacing.md),
        const _FieldLabel(text: 'Email', required: true),
        const SizedBox(height: 6),
        TextField(
          controller: emailController,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: buildFieldDecoration(
            hintText: 'Enter your email address',
            focused: emailEmpty,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        const _FieldLabel(text: 'Phone Number', required: true),
        const SizedBox(height: 6),
        TextField(
          controller: phoneController,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(10),
          ],
          decoration: buildFieldDecoration(
            hintText: 'Enter 10-digit mobile number',
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        const _FieldLabel(text: 'GSTIN (Optional)'),
        const SizedBox(height: 6),
        TextField(
          controller: gstinController,
          textCapitalization: TextCapitalization.characters,
          decoration: buildFieldDecoration(hintText: 'Enter GSTIN'),
        ),
      ],
    );
  }
}

class _PriceDetailsSection extends StatelessWidget {
  const _PriceDetailsSection({
    required this.input,
    required this.formatPrice,
    required this.couponCode,
    required this.couponDiscount,
  });

  final ReviewOrderSummaryInput input;
  final String Function(double) formatPrice;
  final String? couponCode;
  final double couponDiscount;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionTitle(
          icon: LucideIcons.receipt,
          title: 'Price Details',
        ),
        const SizedBox(height: AppSpacing.md),
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.chipBackground,
            borderRadius: AppRadius.mdBorder,
            border: Border.all(color: AppColors.divider),
          ),
          child: Column(
            children: [
              _SummaryRow(
                label: 'Plan Price',
                value: formatPrice(input.taxableAmount),
              ),
              const SizedBox(height: AppSpacing.sm),
              _SummaryRow(
                label: 'GST (18%)',
                value: formatPrice(input.gstAmount),
              ),
              if (input.discountAmount > 0) ...[
                const SizedBox(height: AppSpacing.sm),
                _SummaryRow(
                  label: 'Discount',
                  value: '- ${formatPrice(input.discountAmount)}',
                  valueColor: AppColors.success,
                ),
              ],
              if (couponCode != null && couponDiscount > 0) ...[
                const SizedBox(height: AppSpacing.sm),
                _SummaryRow(
                  label: 'Coupon ($couponCode)',
                  value: '- ${formatPrice(couponDiscount)}',
                  valueColor: AppColors.success,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm + 2,
          ),
          decoration: BoxDecoration(
            color: _orderSummaryTint,
            borderRadius: AppRadius.mdBorder,
            border: Border.all(color: _orderSummaryTintBorder),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total Amount',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                formatPrice(input.discountedPrice - couponDiscount),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.primary),
        const SizedBox(width: AppSpacing.sm),
        Text(
          title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.text, this.required = false});

  final String text;
  final bool required;

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        children: [
          TextSpan(text: text),
          if (required)
            const TextSpan(
              text: ' *',
              style: TextStyle(color: AppColors.error),
            ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.textSecondary,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: valueColor ?? AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}
