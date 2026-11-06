import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/sync/application/sync_ui_state.dart';
import 'package:billing_baba/core/sync/application/sync_ui_state_provider.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_avatar.dart';
import 'package:billing_baba/features/notifications/application/notification_providers.dart';
import 'package:billing_baba/features/notifications/presentation/mobile/widgets/notification_icon_button.dart';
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

  static final ButtonStyle _headerIconStyle = IconButton.styleFrom(
    padding: EdgeInsets.zero,
    minimumSize: const Size(28, 36),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.compact,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final business = ref.watch(sidebarBusinessProvider);
    final userName = ref.watch(authProvider).session?.user.name ?? 'User';
    final firstName = userName.split(' ').first;
    final manualState = ref.watch(manualSyncVisualStateProvider);
    final unreadCount = ref.watch(notificationUnreadCountProvider).value ?? 0;
    final syncing = manualState == ManualSyncVisualState.syncing;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.sm,
        AppSpacing.xs,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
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
              IconButton(
                onPressed: syncing
                    ? null
                    : () => ref
                          .read(manualSyncVisualStateProvider.notifier)
                          .syncNow(),
                icon: syncing
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        LucideIcons.refreshCw,
                        color: manualState == ManualSyncVisualState.failed
                            ? AppColors.warning
                            : AppColors.textPrimary,
                      ),
                color: AppColors.textPrimary,
                iconSize: 22,
                style: _headerIconStyle,
              ),
              if (AppConfig.showMobileNotifications)
                NotificationIconButton(
                  onTap: onNotificationTap,
                  unreadCount: unreadCount,
                ),
              IconButton(
                onPressed: onSettingsTap,
                icon: const Icon(LucideIcons.settings),
                color: AppColors.textPrimary,
                iconSize: 22,
                style: _headerIconStyle,
              ),
            ],
      ),
    );
  }
}
