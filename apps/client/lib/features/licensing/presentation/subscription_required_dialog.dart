import 'package:billing_baba/core/routing/app_navigator_key.dart';
import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';
import 'package:billing_baba/features/licensing/presentation/subscription_required_copy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Shown when a licensed-only action is attempted without an active subscription.
///
/// Returns `true` when the user chose to open Plans & Pricing (navigation ran).
/// Set [closeHostRouteOnNavigate] for full-screen pushed forms (mobile add/edit)
/// so the host route closes after dialog overlays are dismissed.
Future<bool> showSubscriptionRequiredDialog(
  BuildContext context, {
  WidgetRef? ref,
  AccountEntitlements? entitlements,
  bool closeHostRouteOnNavigate = false,
}) async {
  final resolvedEntitlements =
      entitlements ?? ref?.read(accountEntitlementsProvider);
  final copy = SubscriptionRequiredCopy.fromEntitlements(resolvedEntitlements);

  final viewPlans = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: SubscriptionRequiredDialogContent(copy: copy),
    ),
  );

  if (viewPlans != true || !context.mounted) {
    return false;
  }

  final router = GoRouter.of(context);
  _dismissDialogOverlays();
  if (closeHostRouteOnNavigate) {
    rootNavigatorKey.currentState?.pop();
  }
  router.go(AppRoutes.plansPricing);
  return true;
}

void _dismissDialogOverlays() {
  final navigator = rootNavigatorKey.currentState;
  if (navigator == null) return;
  navigator.popUntil((route) => route is! PopupRoute);
}

class SubscriptionRequiredDialogContent extends StatelessWidget {
  const SubscriptionRequiredDialogContent({required this.copy, super.key});

  final SubscriptionRequiredCopy copy;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Material(
        color: AppColors.surface,
        borderRadius: AppRadius.lgBorder,
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(
                    color: AppColors.warningSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.lock_outline_rounded,
                    color: AppColors.warning,
                    size: 32,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                copy.title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                copy.body,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(
                    vertical: AppSpacing.sm + 4,
                  ),
                ),
                child: Text(copy.primaryActionLabel),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Not now'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
