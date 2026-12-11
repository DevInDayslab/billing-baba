import 'dart:async';

import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/platform/desktop_menu_actions.dart';
import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:billing_baba/features/app_lock/domain/app_lock_state.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/dashboard/application/shell_sidebar_provider.dart';
import 'package:billing_baba/features/dashboard/presentation/desktop/widgets/dashboard_typography.dart';
import 'package:billing_baba/features/dashboard/presentation/desktop/widgets/global_search_field.dart';
import 'package:billing_baba/features/dashboard/presentation/desktop/widgets/quick_create_menu.dart';
import 'package:billing_baba/features/dashboard/presentation/desktop/widgets/sync_toolbar_controls.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/licensing/application/license_action_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Shared shell header — search and quick actions on every page.
class AppTopBar extends ConsumerWidget {
  const AppTopBar({this.showMenuButton = false, super.key});

  final bool showMenuButton;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      width: double.infinity,
      height: DashboardSpacing.topBarHeight,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: DashboardColors.border)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 640;
          final isCompact = constraints.maxWidth < 900;

          if (isNarrow) {
            return Row(
              children: [
                if (showMenuButton) ...[
                  _TopBarIconButton(
                    tooltip: 'Open menu',
                    icon: Icons.menu,
                    onPressed: () =>
                        ref.read(shellSidebarProvider.notifier).openDrawer(),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                ],
                const Expanded(child: GlobalSearchField()),
                const SizedBox(width: AppSpacing.xs),
                const _TopBarActions(showQuickButtons: false),
              ],
            );
          }

          return Row(
            children: [
              if (showMenuButton) ...[
                _TopBarIconButton(
                  tooltip: 'Open menu',
                  icon: Icons.menu,
                  onPressed: () =>
                      ref.read(shellSidebarProvider.notifier).openDrawer(),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
              const Expanded(child: GlobalSearchField()),
              const SizedBox(width: AppSpacing.md),
              _TopBarActions(showQuickButtons: !isCompact),
            ],
          );
        },
      ),
    );
  }
}

class _TopBarActions extends ConsumerWidget {
  const _TopBarActions({this.showQuickButtons = true});

  final bool showQuickButtons;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showMacSyncToolbar = AppPlatform.current.isMacOS;
    final previewMode = ref.watch(isDemoExperienceProvider);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showMacSyncToolbar) ...[
          const SyncNowToolbarButton(),
          const CloudSyncToolbarButton(),
          const SizedBox(width: AppSpacing.sm),
        ],
        if (showQuickButtons) ...[
          _QuickActionButton(
            label: previewMode ? 'Subscribe to sell' : 'Add Sale',
            icon: Icons.add,
            backgroundColor: AppColors.error,
            onPressed: () async {
              if (previewMode) {
                if (!context.mounted) return;
                await LicenseActionGuard(ref).ensureLicensed(context);
                return;
              }
              if (!context.mounted) return;
              unawaited(context.push(AppRoutes.addSale));
            },
          ),
          const SizedBox(width: AppSpacing.sm),
          _QuickActionButton(
            label: previewMode ? 'Subscribe to buy' : 'Add Purchase',
            icon: Icons.add,
            backgroundColor: AppColors.primary,
            onPressed: () async {
              if (previewMode) {
                if (!context.mounted) return;
                await LicenseActionGuard(ref).ensureLicensed(context);
                return;
              }
              if (!context.mounted) return;
              unawaited(context.push(AppRoutes.addPurchase));
            },
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
        const QuickCreateMenuButton(),
        const SizedBox(width: AppSpacing.xs),
        const _TopBarOverflowMenu(),
      ],
    );
  }
}

enum _TopBarOverflowAction { lock, settings, logout }

class _TopBarOverflowMenu extends ConsumerWidget {
  const _TopBarOverflowMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final canSettings = DesktopMenuActions.canUseBusinessActions(auth);
    final canLogout = DesktopMenuActions.canLogout(auth);
    // Unlocked means the company has a passcode and it was entered.
    final canLock = ref.watch(
      appLockProvider.select((s) => s.status == AppLockStatus.unlocked),
    );

    return PopupMenuButton<_TopBarOverflowAction>(
      tooltip: 'More options',
      padding: EdgeInsets.zero,
      offset: const Offset(0, AppSpacing.sm),
      icon: const Icon(
        Icons.more_vert,
        size: 20,
        color: AppColors.textSecondary,
      ),
      onSelected: (action) {
        switch (action) {
          case _TopBarOverflowAction.lock:
            ref.read(appLockProvider.notifier).lock();
          case _TopBarOverflowAction.settings:
            DesktopMenuActions.openSettings(ref);
          case _TopBarOverflowAction.logout:
            unawaited(DesktopMenuActions.logout(ref));
        }
      },
      itemBuilder: (context) => [
        if (canLock)
          const PopupMenuItem<_TopBarOverflowAction>(
            value: _TopBarOverflowAction.lock,
            height: 40,
            child: Text('Lock'),
          ),
        PopupMenuItem<_TopBarOverflowAction>(
          value: _TopBarOverflowAction.settings,
          enabled: canSettings,
          height: 40,
          child: const Text('Settings'),
        ),
        PopupMenuItem<_TopBarOverflowAction>(
          value: _TopBarOverflowAction.logout,
          enabled: canLogout,
          height: 40,
          child: Text(
            'Logout',
            style: TextStyle(
              color: canLogout ? AppColors.error : null,
              fontWeight: canLogout ? FontWeight.w600 : null,
            ),
          ),
        ),
      ],
    );
  }
}

class _TopBarIconButton extends StatelessWidget {
  const _TopBarIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      icon: Icon(icon, size: 20, color: AppColors.textSecondary),
      onPressed: onPressed,
      padding: const EdgeInsets.all(AppSpacing.sm),
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      visualDensity: VisualDensity.compact,
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  const _QuickActionButton({
    required this.label,
    required this.icon,
    required this.backgroundColor,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color backgroundColor;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: backgroundColor,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.sm + 2,
        ),
        minimumSize: const Size(0, 40),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
      ),
      icon: Icon(icon, size: 18),
      label: Text(
        label,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    );
  }
}
