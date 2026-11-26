import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/auth/presentation/shared/delete_account_flow.dart';
import 'package:billing_baba/features/collaboration/application/permission_service_provider.dart';
import 'package:billing_baba/features/settings/application/mobile_menu_catalog.dart';
import 'package:billing_baba/features/settings/models/settings_sub_route.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_bottom_navigation.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Settings section picker — one row per category (mobile shell hub).
class MobileSettingsSectionsMenu extends ConsumerWidget {
  const MobileSettingsSectionsMenu({super.key});

  static IconData _iconForRoute(String route) {
    return switch (route) {
      AppRoutes.settingsGeneral => LucideIcons.settings,
      AppRoutes.settingsTransaction => LucideIcons.receipt,
      AppRoutes.settingsPrint => LucideIcons.printer,
      AppRoutes.settingsTaxes => LucideIcons.percent,
      AppRoutes.settingsTransactionMessages => LucideIcons.messageSquare,
      AppRoutes.settingsParty => LucideIcons.users,
      AppRoutes.itemsSettings => LucideIcons.package,
      AppRoutes.settingsServiceReminders => LucideIcons.bell,
      AppRoutes.settingsAccounting => LucideIcons.bookOpen,
      AppRoutes.settingsMultiCurrency => LucideIcons.badgeDollarSign,
      AppRoutes.settingsIntegrationsNazdikwala => LucideIcons.link2,
      _ => LucideIcons.settings2,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final bottomPadding = MobileBottomNavigation.contentBottomPadding(context);

    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        bottomPadding + AppSpacing.md,
      ),
      children: [
        MobileCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < SettingsSubRoutes.items.length; i++) ...[
                if (i > 0)
                  const Divider(
                    height: 1,
                    thickness: 1,
                    color: Color(0xFFE8EAED),
                  ),
                _SettingsSectionRow(
                  icon: _iconForRoute(SettingsSubRoutes.items[i].route),
                  title: SettingsSubRoutes.titleForRoute(
                    SettingsSubRoutes.items[i].route,
                  ),
                  showProBadge: SettingsSubRoutes.items[i].showProBadge,
                  onTap: () => context.go(SettingsSubRoutes.items[i].route),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'Choose a category to configure your business.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        // Plans and account deletion must be reachable by tapping on mobile
        // (App Store guidelines 3.1.2 and 5.1.1(v)).
        MobileCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              if (ref.watch(permissionServiceProvider).hasFullAccess) ...[
                _SettingsSectionRow(
                  icon: LucideIcons.award,
                  title: 'Plans & Pricing',
                  onTap: () => context.push(AppRoutes.plansPricing),
                ),
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFFE8EAED),
                ),
              ],
              _SettingsSectionRow(
                icon: LucideIcons.userX,
                title: 'Delete account',
                color: AppColors.error,
                onTap: () => DeleteAccountFlow.start(context, ref),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        MobileCard(
          padding: EdgeInsets.zero,
          onTap: () => MobileMenuNavigation.confirmLogout(context, ref),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    LucideIcons.logOut,
                    size: 20,
                    color: AppColors.error,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    'Logout',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.error,
                    ),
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

class _SettingsSectionRow extends StatelessWidget {
  const _SettingsSectionRow({
    required this.icon,
    required this.title,
    required this.onTap,
    this.showProBadge = false,
    this.color,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final bool showProBadge;

  /// Overrides the icon and title colour (used for destructive rows).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: (color ?? AppColors.primary).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 20, color: color ?? AppColors.primary),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: color ?? AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (showProBadge) ...[
                      const SizedBox(width: AppSpacing.xs),
                      const _ProBadge(),
                    ],
                  ],
                ),
              ),
              Icon(
                LucideIcons.chevronRight,
                size: 20,
                color: AppColors.textSecondary.withValues(alpha: 0.55),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProBadge extends StatelessWidget {
  const _ProBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 18,
      height: 18,
      decoration: const BoxDecoration(
        color: Color(0xFF2563EB),
        shape: BoxShape.circle,
      ),
      child: const Icon(
        LucideIcons.crown,
        size: 10,
        color: Colors.white,
      ),
    );
  }
}
