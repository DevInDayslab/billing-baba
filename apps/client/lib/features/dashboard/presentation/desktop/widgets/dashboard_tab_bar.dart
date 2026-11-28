import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/dashboard/application/dashboard_widget_preferences_provider.dart';
import 'package:billing_baba/features/dashboard/models/dashboard_side_widget.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_chat_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_online_orders_provider.dart';
import 'package:billing_baba/features/dashboard/presentation/desktop/widgets/dashboard_typography.dart';
import 'package:billing_baba/features/notifications/presentation/desktop/desktop_notification_popover.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DashboardTabBar extends ConsumerWidget {
  const DashboardTabBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeTab = ref.watch(dashboardActiveTabProvider);
    final pendingOnlineOrders = ref
        .watch(nazdikwalaOnlineOrdersProvider)
        .pendingCount;
    final unreadMessages = ref
        .watch(nazdikwalaConversationsProvider)
        .unreadCount;

    return Container(
      width: double.infinity,
      height: DashboardSpacing.tabBarHeight,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: DashboardColors.border)),
      ),
      child: Row(
        children: [
          for (final tab in DashboardHomeTab.tabBarTabs)
            Expanded(
              child: _DashboardTabItem(
                label: tab.label,
                isActive: activeTab == tab,
                showAttentionDot:
                    (tab == DashboardHomeTab.myOnlineStore &&
                        pendingOnlineOrders > 0) ||
                    (tab == DashboardHomeTab.messages && unreadMessages > 0),
                onTap: () =>
                    ref.read(dashboardActiveTabProvider.notifier).select(tab),
              ),
            ),
          const Padding(
            padding: EdgeInsets.only(right: AppSpacing.sm),
            child: DesktopNotificationBellAnchor(),
          ),
        ],
      ),
    );
  }
}

class _DashboardTabItem extends StatefulWidget {
  const _DashboardTabItem({
    required this.label,
    required this.isActive,
    required this.onTap,
    this.showAttentionDot = false,
  });

  final String label;
  final bool isActive;
  final VoidCallback onTap;
  final bool showAttentionDot;

  @override
  State<_DashboardTabItem> createState() => _DashboardTabItemState();
}

class _DashboardTabItemState extends State<_DashboardTabItem> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        onTap: widget.onTap,
        hoverColor: AppColors.background,
        child: Container(
          height: DashboardSpacing.tabBarHeight,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          decoration: BoxDecoration(
            color: _hovered && !widget.isActive
                ? AppColors.background.withValues(alpha: 0.6)
                : Colors.transparent,
            border: Border(
              bottom: BorderSide(
                color: widget.isActive ? AppColors.error : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: DashboardTypography.tabLabel.copyWith(
                    fontWeight: widget.isActive
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: widget.isActive
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                  ),
                ),
                if (widget.showAttentionDot) ...[
                  const SizedBox(width: 6),
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: AppColors.warning,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
