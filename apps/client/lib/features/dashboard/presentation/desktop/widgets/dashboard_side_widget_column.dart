import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/dashboard/application/dashboard_widget_preferences_provider.dart';
import 'package:billing_baba/features/dashboard/dashboard_navigation.dart';
import 'package:billing_baba/features/dashboard/models/dashboard_model.dart';
import 'package:billing_baba/features/dashboard/models/dashboard_side_widget.dart';
import 'package:billing_baba/features/dashboard/models/requests/dashboard_requests.dart';
import 'package:billing_baba/features/dashboard/presentation/desktop/widgets/dashboard_side_widget_cards.dart';
import 'package:billing_baba/features/dashboard/presentation/desktop/widgets/dashboard_typography.dart';
import 'package:billing_baba/features/dashboard/presentation/desktop/widgets/dashboard_widget_picker.dart';
import 'package:billing_baba/features/dashboard/presentation/widgets/dashboard_accountant_module_entry.dart';
import 'package:billing_baba/features/settings/application/expiry_tracking_provider.dart';
import 'package:billing_baba/shared/layout/dashboard_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DashboardSideWidgetColumn extends ConsumerWidget {
  const DashboardSideWidgetColumn({
    required this.dashboard,
    required this.period,
    super.key,
  });

  final DashboardModel dashboard;
  final DashboardPeriod period;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metrics = DashboardLayoutScope.of(context);
    final expiryOn = ref.watch(expiryTrackingEnabledProvider);
    final visible = DashboardSideWidget.pinLowStockFirst(
      ref
          .watch(dashboardWidgetPreferencesProvider)
          .where((w) => w != DashboardSideWidget.expiringSoon || expiryOn)
          .toList(),
    );
    const tileGap = DashboardLayout.sideWidgetTileGap;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DashboardAccountantModuleEntry(),
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (visible.isEmpty)
                    const DashboardSideWidgetsEmptyState()
                  else
                    for (var i = 0; i < visible.length; i++) ...[
                      _TappableSideWidget(
                        widget: visible[i],
                        child: _buildWidget(context, ref, visible[i]),
                      ),
                      if (i < visible.length - 1)
                        const SizedBox(height: tileGap),
                    ],
                ],
              ),
            ),
          ),
        ),
        SizedBox(height: metrics.gap),
        DashboardWidgetPicker(dashboard: dashboard, dashed: true),
      ],
    );
  }

  Widget _buildWidget(
    BuildContext context,
    WidgetRef ref,
    DashboardSideWidget widget,
  ) {
    return switch (widget) {
      DashboardSideWidget.purchases => DashboardPurchasesSideWidget(
        purchases: dashboard.purchases,
        period: period,
      ),
      DashboardSideWidget.expenses => DashboardExpensesSideWidget(
        expenses: dashboard.finance.expenses,
        period: period,
      ),
      DashboardSideWidget.lowStock => DashboardLowStockSideWidget(
        inventory: dashboard.inventory,
      ),
      DashboardSideWidget.expiringSoon => DashboardExpiringSoonSideWidget(
        inventory: dashboard.inventory,
        onSeeMore: () =>
            DashboardNavigation.openExpiringStockReport(context, ref),
      ),
      DashboardSideWidget.stockValue => DashboardStockValueSideWidget(
        stockValue: dashboard.inventory.totalStockValue,
      ),
      DashboardSideWidget.cashInHand => DashboardCashInHandSideWidget(
        cashIn: dashboard.finance.cashIn,
      ),
      DashboardSideWidget.bankBalance => DashboardBankBalanceSideWidget(
        bankBalance: dashboard.finance.bankBalance,
      ),
    };
  }
}

class _TappableSideWidget extends ConsumerWidget {
  const _TappableSideWidget({required this.widget, required this.child});

  final DashboardSideWidget widget;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => DashboardNavigation.openSideWidget(context, ref, widget),
        borderRadius: DashboardDecor.cardRadius,
        hoverColor: AppColors.background.withValues(alpha: 0.7),
        child: child,
      ),
    );
  }
}
