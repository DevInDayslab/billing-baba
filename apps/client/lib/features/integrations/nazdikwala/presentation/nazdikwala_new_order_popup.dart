import 'dart:async';

import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/dashboard/application/dashboard_widget_preferences_provider.dart';
import 'package:billing_baba/features/dashboard/models/dashboard_side_widget.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_online_orders_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_order_popup_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/nazdikwala_online_orders_screen.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/widgets/nazdikwala_order_expired_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class NazdikwalaNewOrderPopupCard extends ConsumerStatefulWidget {
  const NazdikwalaNewOrderPopupCard({
    required this.order,
    required this.isBusy,
    super.key,
  });

  final NazdikwalaOnlineOrder order;
  final bool isBusy;

  @override
  ConsumerState<NazdikwalaNewOrderPopupCard> createState() =>
      _NazdikwalaNewOrderPopupCardState();
}

class _NazdikwalaNewOrderPopupCardState
    extends ConsumerState<NazdikwalaNewOrderPopupCard> {
  Timer? _acceptanceExpiryTimer;
  bool _expiredOverlayVisible = false;

  static const _accent = Color(0xFFF97316);
  static const _accentSoft = Color(0xFFFFF7ED);

  @override
  void initState() {
    super.initState();
    _expiredOverlayVisible = widget.order.isAcceptanceExpired;
    _scheduleAcceptanceExpiryTimer();
  }

  @override
  void didUpdateWidget(covariant NazdikwalaNewOrderPopupCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.order.id != widget.order.id ||
        oldWidget.order.acceptanceExpiresAt !=
            widget.order.acceptanceExpiresAt) {
      if (widget.order.isAcceptanceExpired && !_expiredOverlayVisible) {
        setState(() => _expiredOverlayVisible = true);
      }
      _scheduleAcceptanceExpiryTimer();
    }
  }

  @override
  void dispose() {
    _acceptanceExpiryTimer?.cancel();
    super.dispose();
  }

  void _scheduleAcceptanceExpiryTimer() {
    _acceptanceExpiryTimer?.cancel();
    if (widget.order.isAcceptanceExpired) return;

    final expiresAt = widget.order.acceptanceExpiresAt;
    if (expiresAt == null) return;

    final remaining = expiresAt.toUtc().difference(DateTime.now().toUtc());
    if (remaining <= Duration.zero) {
      _handleAcceptanceExpired();
      return;
    }
    _acceptanceExpiryTimer = Timer(remaining, _handleAcceptanceExpired);
  }

  void _handleAcceptanceExpired() {
    if (!mounted) return;
    setState(() => _expiredOverlayVisible = true);
    unawaited(
      ref
          .read(nazdikwalaOnlineOrdersProvider.notifier)
          .refresh(fromNazdikwala: true),
    );
  }

  bool get _showExpiredOverlay =>
      _expiredOverlayVisible || widget.order.isAcceptanceExpired;

  @override
  Widget build(BuildContext context) {
    final notifier = ref.read(nazdikwalaOrderPopupProvider.notifier);
    final popupState = ref.watch(nazdikwalaOrderPopupProvider);
    final error = popupState.mutationError;
    final order = widget.order;
    final isBusy = widget.isBusy;

    return Material(
      elevation: 12,
      shadowColor: Colors.black.withValues(alpha: 0.22),
      borderRadius: BorderRadius.circular(16),
      color: AppColors.surface,
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, minWidth: 340),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _accentSoft,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          LucideIcons.bellRing,
                          color: _accent,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'NEW ORDER',
                              style: AppTypography.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textSecondary,
                                letterSpacing: 0.6,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              order.displayOrderNumber,
                              style: AppTypography.inter(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                                height: 1.15,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: isBusy
                            ? null
                            : () => notifier.dismissActive(),
                        icon: const Icon(Icons.close, size: 20),
                        tooltip: 'Close',
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    order.displaySubtitle,
                    style: AppTypography.inter(
                      fontSize: 14,
                      color: AppColors.textSecondary,
                      height: 1.4,
                    ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      error,
                      style: AppTypography.inter(
                        fontSize: 12,
                        color: AppColors.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: isBusy
                              ? null
                              : () => notifier.rejectActive(),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            side: const BorderSide(color: AppColors.divider),
                          ),
                          child: const Text('Decline'),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      TextButton(
                        onPressed: isBusy
                            ? null
                            : () {
                                notifier.dismissActive();
                                if (AppPlatform.current.isDesktop) {
                                  ref
                                      .read(dashboardActiveTabProvider.notifier)
                                      .select(DashboardHomeTab.myOnlineStore);
                                  context.go(AppRoutes.home);
                                } else {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          const NazdikwalaOnlineOrdersScreen(),
                                    ),
                                  );
                                }
                              },
                        child: const Text('View details'),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: FilledButton(
                          onPressed: isBusy
                              ? null
                              : () => notifier.acceptActive(),
                          style: FilledButton.styleFrom(
                            backgroundColor: _accent,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          child: isBusy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('Accept'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Center(
                    child: TextButton(
                      onPressed: isBusy
                          ? null
                          : () => context.go(
                              AppRoutes.settingsIntegrationsNazdikwala,
                            ),
                      child: Text(
                        'Turn off in Settings → Nazdikwala',
                        style: AppTypography.inter(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_showExpiredOverlay)
              Positioned.fill(
                child: NazdikwalaOrderExpiredOverlay(
                  onBackToOrders: () => notifier.dismissActive(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
