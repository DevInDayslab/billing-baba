import 'package:billing_baba/core/platform/mobile_platform_scope.dart';
import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/dashboard/presentation/mobile/application/mobile_home_controller.dart';
import 'package:billing_baba/features/dashboard/presentation/mobile/application/mobile_home_models.dart';
import 'package:billing_baba/features/dashboard/presentation/mobile/widgets/home/mobile_app_header.dart';
import 'package:billing_baba/features/dashboard/presentation/mobile/widgets/home/mobile_home_alerts_tab.dart';
import 'package:billing_baba/features/dashboard/presentation/mobile/widgets/home/mobile_home_business_overview_tab.dart';
import 'package:billing_baba/features/dashboard/presentation/mobile/widgets/home/mobile_home_tab_bar.dart';
import 'package:billing_baba/features/dashboard/presentation/mobile/widgets/home/mobile_home_transaction_details_tab.dart';
import 'package:billing_baba/features/dashboard/presentation/mobile/widgets/mobile_home_search_bar.dart';
import 'package:billing_baba/features/tasks/application/tasks_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Purple-themed mobile home with Business Overview, Transactions, and Alerts.
///
/// App header, search, and home tabs stay pinned. Tab content slides in a
/// [PageView] so switching views does not rebuild the chrome.
class MobileHomePage extends ConsumerStatefulWidget {
  const MobileHomePage({super.key});

  @override
  ConsumerState<MobileHomePage> createState() => _MobileHomePageState();
}

class _MobileHomePageState extends ConsumerState<MobileHomePage> {
  late final PageController _pageController;

  /// Page index of an in-flight tab-bar animation. [PageView.onPageChanged]
  /// also fires for pages crossed along the way; applying those would call
  /// [PageController.animateToPage] again from inside the scroll notification
  /// and throw for a frame.
  int? _animatingTo;

  /// True while [onPageChanged] is writing the swiped page into the controller,
  /// so the listener does not start a second animation for the same change.
  bool _viewFromPage = false;

  static int _viewIndex(MobileHomeView view) => switch (view) {
    MobileHomeView.businessOverview => 0,
    MobileHomeView.transactionDetails => 1,
    MobileHomeView.alerts => 2,
  };

  static MobileHomeView _viewAt(int index) => switch (index) {
    0 => MobileHomeView.businessOverview,
    1 => MobileHomeView.transactionDetails,
    _ => MobileHomeView.alerts,
  };

  @override
  void initState() {
    super.initState();
    final homeState = ref.read(mobileHomeControllerProvider);
    _pageController = PageController(
      initialPage: _viewIndex(homeState.activeView),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onViewChanged(MobileHomeView view) {
    ref.read(mobileHomeControllerProvider.notifier).setView(view);
  }

  void _animateToView(MobileHomeView view) {
    if (!_pageController.hasClients) return;
    final target = _viewIndex(view);
    if (_animatingTo == target) return;
    final current = _pageController.page?.round();
    if (current == target) return;
    _animatingTo = target;
    _pageController
        .animateToPage(
          target,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        )
        .whenComplete(() {
          if (!mounted || _animatingTo != target) return;
          _animatingTo = null;
        });
  }

  void _onPageChanged(int index) {
    if (_animatingTo != null) {
      if (index == _animatingTo) _animatingTo = null;
      return;
    }
    _viewFromPage = true;
    ref.read(mobileHomeControllerProvider.notifier).setView(_viewAt(index));
    _viewFromPage = false;
  }

  Widget _buildScrollChrome({
    required MobileHomeView activeView,
    required int alertsBadge,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const MobileHomeSearchBar(),
        MobileHomeTabBar(
          activeView: activeView,
          onChanged: _onViewChanged,
          alertsBadgeCount: alertsBadge,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final homeState = ref.watch(mobileHomeControllerProvider);
    final tasks = ref.watch(tasksProvider).value ?? const [];
    final alertsBadge = mobileHomeAlertsBadgeCount(tasks);

    ref.listen(mobileHomeControllerProvider, (previous, next) {
      if (_viewFromPage) return;
      if (previous?.activeView != next.activeView) {
        _animateToView(next.activeView);
      }
    });

    return MobilePlatformScope(
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppTheme.lightSystemUi,
        child: ColoredBox(
          color: AppColors.background,
          child: Column(
            children: [
              ColoredBox(
                color: AppColors.surface,
                child: SafeArea(
                  bottom: false,
                  child: MobileAppHeader(
                    onBusinessTap: () => context.push(AppRoutes.businessList),
                    onSettingsTap: () => context.push(AppRoutes.settingsMenu),
                    onNotificationTap: () =>
                        context.push(AppRoutes.notifications),
                  ),
                ),
              ),
              _buildScrollChrome(
                activeView: homeState.activeView,
                alertsBadge: alertsBadge,
              ),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  onPageChanged: _onPageChanged,
                  children: const [
                    MobileHomeBusinessOverviewTab(key: ValueKey('overview')),
                    MobileHomeTransactionDetailsTab(
                      key: ValueKey('transactions'),
                    ),
                    MobileHomeAlertsTab(key: ValueKey('alerts')),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
