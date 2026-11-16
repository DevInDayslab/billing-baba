import 'dart:async';

import 'package:billing_baba/core/platform/mobile_platform_scope.dart';
import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/routing/mobile_document_routes.dart';
import 'package:billing_baba/core/shell/shell_system_back_scope.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/dashboard/presentation/mobile/application/mobile_home_controller.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_online_order_notification_watcher.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/nazdikwala_order_popup_overlay.dart';
import 'package:billing_baba/features/parties/parties_navigation.dart';
import 'package:billing_baba/features/dashboard/presentation/mobile/application/mobile_home_models.dart';
import 'package:billing_baba/shared/image/image_startup_warmup.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_bottom_navigation.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_nav_destinations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Authenticated mobile shell with bottom navigation (Home, Items, POS, Parties, Reports).
class MobileShell extends ConsumerStatefulWidget {
  const MobileShell({
    required this.child,
    super.key,
  });

  final Widget child;

  @override
  ConsumerState<MobileShell> createState() => _MobileShellState();
}

class _MobileShellState extends ConsumerState<MobileShell> {
  MobileNavTab _visibleTab = MobileNavTab.home;
  int _slideDirection = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final businessId = ref.read(sidebarBusinessProvider).id;
      if (businessId != null && businessId.isNotEmpty) {
        unawaited(
          ref.read(imageStartupWarmupProvider).run(businessId: businessId),
        );
      }
    });
  }

  void _onTabSelected(MobileNavTab tab) {
    final destination = MobileNavDestinations.destinationForTab(tab);
    if (destination == null) return;

    final router = GoRouter.of(context);
    // Prefer router.state — GoRouterState.of(shell) can lag behind pushed pages.
    final location = router.state.uri.path;
    final alreadyAtRoot = location == destination.route;

    // Coming back to Home always opens Business Overview.
    if (tab == MobileNavTab.home) {
      ref
          .read(mobileHomeControllerProvider.notifier)
          .setView(MobileHomeView.businessOverview);
    }

    if (tab == MobileNavTab.parties) {
      PartiesNavigation.prepareSidebarEntry(ref);
    }

    if (!alreadyAtRoot) {
      // Switching tabs or returning from a nested route under this tab.
      context.go(destination.route);
      return;
    }

    // Path is already the tab root — still clear any leftover push history.
    while (router.canPop()) {
      router.pop();
    }
  }

  /// Slides the shell body when the primary tab changes.
  /// Nested routes under the same tab keep the router’s own transition.
  Widget _animatedTabBody(MobileNavTab tab) {
    final nextIndex = tab.index;
    if (nextIndex != _visibleTab.index) {
      _slideDirection = nextIndex > _visibleTab.index ? 1 : -1;
      _visibleTab = tab;
    }

    return ClipRect(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (currentChild, previousChildren) {
          return Stack(
            fit: StackFit.expand,
            children: [
              ...previousChildren,
              ?currentChild,
            ],
          );
        },
        transitionBuilder: (child, animation) {
          final isOutgoing = animation.status == AnimationStatus.reverse;
          final beginX = (isOutgoing ? -_slideDirection : _slideDirection) * 0.22;
          final slide = Tween<Offset>(
            begin: Offset(beginX, 0),
            end: Offset.zero,
          ).animate(animation);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(position: slide, child: child),
          );
        },
        child: KeyedSubtree(
          key: ValueKey<MobileNavTab>(tab),
          child: widget.child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(nazdikwalaOnlineOrderNotificationWatcherProvider);
    final location = GoRouter.of(context).state.uri.path;
    final currentTab = MobileNavDestinations.tabForLocation(location);
    final hideBottomNav =
        location == AppRoutes.pos ||
        location == AppRoutes.saleScreen ||
        location == AppRoutes.utilitiesAddItemsBarcode ||
        MobileDocumentRoutes.hidesBottomNavigation(location);

    return ShellSystemBackScope(
      onBeforeHome: () {
        ref
            .read(mobileHomeControllerProvider.notifier)
            .setView(MobileHomeView.businessOverview);
      },
      child: MobilePlatformScope(
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: AppTheme.lightSystemUi,
          child: Scaffold(
            backgroundColor: AppColors.background,
            extendBody: true,
            body: NazdikwalaOrderPopupOverlay(
              child: _animatedTabBody(currentTab),
            ),
            bottomNavigationBar: hideBottomNav
                ? null
                : MobileBottomNavigation(
                    currentTab: currentTab,
                    onTabSelected: _onTabSelected,
                  ),
          ),
        ),
      ),
    );
  }
}
