import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/sync/application/sync_ui_state.dart';
import 'package:billing_baba/core/sync/application/sync_ui_state_provider.dart';
import 'package:billing_baba/core/sync/models/sync_state.dart';
import 'package:billing_baba/core/sync/providers/sync_providers.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_avatar.dart';
import 'package:billing_baba/features/notifications/application/notification_providers.dart';
import 'package:billing_baba/features/notifications/presentation/mobile/widgets/notification_icon_button.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_header_icon_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Compact mobile header — profile, business selector, and icon actions.
class MobileAppHeader extends ConsumerWidget {
  const MobileAppHeader({
    super.key,
    this.onNotificationTap,
    this.onSettingsTap,
    this.onBusinessTap,
    this.showWelcome = true,
  });

  final VoidCallback? onNotificationTap;
  final VoidCallback? onSettingsTap;
  final VoidCallback? onBusinessTap;
  final bool showWelcome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final business = ref.watch(sidebarBusinessProvider);
    final userName = ref.watch(authProvider).session?.user.name ?? 'User';
    final firstName = userName.split(' ').first;
    final manualState = ref.watch(manualSyncVisualStateProvider);
    final syncLifecycle =
        ref.watch(syncStateProvider).value?.lifecycle ??
        SyncLifecycleState.idle;
    final unreadCount = ref.watch(notificationUnreadCountProvider).value ?? 0;
    final syncing =
        manualState == ManualSyncVisualState.syncing ||
        syncLifecycle == SyncLifecycleState.syncing;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Row(
        children: [
          InkWell(
            onTap: onBusinessTap,
            borderRadius: BorderRadius.circular(22),
            child: BusinessAvatar(
              name: userName,
              seed: business.seed,
              diameter: 44,
              logoUrl: business.logoUrl,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: InkWell(
              onTap: onBusinessTap,
              borderRadius: AppRadius.smBorder,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showWelcome)
                    Text(
                      'Welcome, $firstName 👋',
                      style: AppTypography.inter(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        height: 1.2,
                      ),
                    ),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          business.name,
                          style: AppTypography.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                            height: 1.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Icon(
                        LucideIcons.chevronDown,
                        color: AppColors.textPrimary,
                        size: 20,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                onPressed: syncing
                    ? null
                    : () => ref
                          .read(manualSyncVisualStateProvider.notifier)
                          .syncNow(),
                icon: _syncHeaderIcon(manualState, syncing),
                color: AppColors.textPrimary,
                iconSize: MobileHeaderIconMetrics.iconSize,
                style: MobileHeaderIconMetrics.buttonStyle(),
              ),
              if (manualState == ManualSyncVisualState.completed)
                Text(
                  'Synced',
                  style: AppTypography.inter(
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    color: AppColors.success,
                    height: 1,
                  ),
                ),
            ],
          ),
          const SizedBox(width: AppSpacing.sm),
          if (AppConfig.showMobileNotifications) ...[
            NotificationIconButton(
              onTap: onNotificationTap,
              unreadCount: unreadCount,
            ),
            const SizedBox(width: AppSpacing.sm),
          ],
          MobileHeaderIconButton(
            icon: LucideIcons.settings,
            onPressed: onSettingsTap,
            tooltip: 'Settings',
          ),
        ],
      ),
    );
  }
}

Widget _syncHeaderIcon(ManualSyncVisualState manualState, bool syncing) {
  const size = MobileHeaderIconMetrics.iconSize;
  if (syncing) {
    return const SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
  }

  return switch (manualState) {
    ManualSyncVisualState.completed => const Icon(
      LucideIcons.circleCheck,
      color: AppColors.success,
    ),
    ManualSyncVisualState.failed => const Icon(
      LucideIcons.refreshCw,
      color: AppColors.warning,
    ),
    ManualSyncVisualState.idle || ManualSyncVisualState.syncing => const Icon(
      LucideIcons.refreshCw,
      color: AppColors.textPrimary,
    ),
  };
}