import 'package:billing_baba/features/dashboard/application/dashboard_provider.dart';
import 'package:billing_baba/features/dashboard/dashboard_navigation.dart';
import 'package:billing_baba/features/dashboard/presentation/mobile/widgets/home/mobile_financial_assets_row.dart';
import 'package:billing_baba/features/dashboard/presentation/mobile/widgets/home/mobile_home_quick_actions.dart';
import 'package:billing_baba/features/dashboard/presentation/widgets/dashboard_accountant_module_entry.dart';
import 'package:billing_baba/features/dashboard/presentation/mobile/widgets/home/mobile_home_todays_business_carousel.dart';
import 'package:billing_baba/features/dashboard/presentation/mobile/widgets/home/mobile_money_cards.dart';
import 'package:billing_baba/shared/widgets/app_error.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_bottom_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Business Overview tab — matches home mockup section order.
class MobileHomeBusinessOverviewTab extends ConsumerStatefulWidget {
  const MobileHomeBusinessOverviewTab({
    this.scrollChrome,
    super.key,
  });

  /// Optional chrome that scrolls with this tab. Home pins search and tabs
  /// above the page view, so this stays null there.
  final Widget? scrollChrome;

  @override
  ConsumerState<MobileHomeBusinessOverviewTab> createState() =>
      _MobileHomeBusinessOverviewTabState();
}

class _MobileHomeBusinessOverviewTabState
    extends ConsumerState<MobileHomeBusinessOverviewTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final dashboardAsync = ref.watch(dashboardProvider);

    return dashboardAsync.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      loading: () => RefreshIndicator(
        onRefresh: () => ref.read(dashboardProvider.notifier).refresh(),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (widget.scrollChrome != null)
              SliverToBoxAdapter(child: widget.scrollChrome),
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
        ),
      ),
      error: (error, _) => RefreshIndicator(
        onRefresh: () => ref.read(dashboardProvider.notifier).refresh(),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (widget.scrollChrome != null)
              SliverToBoxAdapter(child: widget.scrollChrome),
            SliverFillRemaining(
              hasScrollBody: false,
              child: AppError(
                message: error.toString(),
                onRetry: () => ref.read(dashboardProvider.notifier).refresh(),
              ),
            ),
          ],
        ),
      ),
      data: (viewState) {
        final dashboard = viewState.dashboard;

        final scrollBottomInset =
            MobileBottomNavigation.homeTabScrollBottomInset(context);

        return RefreshIndicator(
          onRefresh: () => ref.read(dashboardProvider.notifier).refresh(),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (widget.scrollChrome != null)
                SliverToBoxAdapter(child: widget.scrollChrome),
              const SliverToBoxAdapter(child: MobileHomeQuickActions()),
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: DashboardAccountantModuleEntry(),
                ),
              ),
              const SliverToBoxAdapter(
                child: MobileHomeTodaysBusinessCarousel(),
              ),
              SliverToBoxAdapter(
                child: MobileMoneyCards(
                  overview: dashboard.overview,
                  onYoullGetTap: () =>
                      DashboardNavigation.openReceivables(context, ref),
                  onYoullGiveTap: () =>
                      DashboardNavigation.openPayables(context, ref),
                  onHeaderTap: () =>
                      DashboardNavigation.openReceivables(context, ref),
                ),
              ),
              SliverToBoxAdapter(
                child: MobileFinancialAssetsRow(dashboard: dashboard),
              ),
              SliverPadding(
                padding: EdgeInsets.only(bottom: scrollBottomInset),
                sliver: const SliverToBoxAdapter(child: SizedBox.shrink()),
              ),
            ],
          ),
        );
      },
    );
  }
}
