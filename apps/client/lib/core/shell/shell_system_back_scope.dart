import 'dart:async';

import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/features/settings/models/settings_sub_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

/// Bottom-nav tab roots (no inner stack) — back shows exit confirmation on mobile.
bool isMobileBottomNavRoot(String path) {
  return path == AppRoutes.home ||
      path == AppRoutes.items ||
      path == AppRoutes.partyDetails ||
      path == AppRoutes.reports ||
      path == AppRoutes.saleScreen;
}

/// Parent tab route when [path] is a nested sibling `go` (no push stack).
String? mobileCoarseBackParent(String path) {
  if (isMobileBottomNavRoot(path) || _isMobileSettingsBackPath(path)) {
    return null;
  }
  if (path.startsWith('${AppRoutes.reports}/')) return AppRoutes.reports;
  if (path.startsWith('${AppRoutes.items}/')) return AppRoutes.items;
  if (path.startsWith('${AppRoutes.parties}/')) return AppRoutes.partyDetails;
  return null;
}

bool _isMobileSettingsBackPath(String path) {
  return path == AppRoutes.settings ||
      path.startsWith('${AppRoutes.settings}/') ||
      SettingsSubRoutes.isConfigSectionPath(path);
}

/// Shared mobile back used by the shell PopScope and mobile app bar leading button.
Future<bool> runMobileShellBackAction(
  BuildContext context, {
  VoidCallback? onBeforeHome,
}) async {
  final router = GoRouter.of(context);
  final path = router.state.uri.path;

  final route = ModalRoute.of(context);
  if (route != null && !route.isCurrent) {
    final root = router.routerDelegate.navigatorKey.currentState;
    if (root != null && root.canPop()) {
      root.pop();
      return true;
    }
  }

  if (_isMobileSettingsBackPath(path)) {
    await navigateBackFromMobileSettingsRoute(context);
    return true;
  }

  if (await popShellRouteNavigators(router)) return true;
  if (!context.mounted) return true;

  if (AppPlatform.current.isMobile &&
      isMobileBottomNavRoot(path) &&
      !innerShellNavigatorCanPop(router)) {
    return _mobileExitBackGuard.consumeOrConfirmExit(context);
  }

  if (AppPlatform.current.isMobile) {
    final parent = mobileCoarseBackParent(path);
    if (parent != null) {
      router.go(parent);
      return true;
    }
  }

  if (path == AppRoutes.home) return false;

  onBeforeHome?.call();
  router.go(AppRoutes.home);
  return true;
}

/// App-bar back: same stack rules as system back, but never finishes the app.
Future<void> navigateMobileAppBarBack(BuildContext context) async {
  await runMobileShellBackAction(context);
}

/// Keeps the system back button inside the signed-in shell.
///
/// Bottom-nav sections are sibling routes (`go`), so the shell navigator has
/// nothing to pop and Android would otherwise finish the activity. Back closes
/// a stacked page when one exists. On mobile tab roots, back must be pressed
/// twice to exit the app.
class ShellSystemBackScope extends StatefulWidget {
  const ShellSystemBackScope({
    required this.child,
    this.onBeforeHome,
    super.key,
  });

  final Widget child;

  /// Runs once, just before navigation to Home (for example resetting the
  /// mobile home view).
  final VoidCallback? onBeforeHome;

  @override
  State<ShellSystemBackScope> createState() => _ShellSystemBackScopeState();
}

class _ShellSystemBackScopeState extends State<ShellSystemBackScope> {
  bool _handling = false;
  GoRouterDelegate? _routerDelegate;
  String? _watchedPath;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
  }

  @override
  void dispose() {
    _routerDelegate?.removeListener(_onRouteChanged);
    super.dispose();
  }

  void _attachRouterListener(BuildContext context) {
    final delegate = GoRouter.of(context).routerDelegate;
    if (identical(_routerDelegate, delegate)) return;
    _routerDelegate?.removeListener(_onRouteChanged);
    _routerDelegate = delegate;
    delegate.addListener(_onRouteChanged);
    _watchedPath = GoRouter.of(context).state.uri.path;
  }

  void _onRouteChanged() {
    final path = _routerDelegate?.state.uri.path;
    if (path == null || path == _watchedPath) return;
    _watchedPath = path;
    _mobileExitBackGuard.reset();
  }

  @override
  Widget build(BuildContext context) {
    _attachRouterListener(context);
    final router = GoRouter.of(context);
    final path = router.state.uri.path;
    final route = ModalRoute.of(context);
    final allowExit =
        !AppPlatform.current.isMobile &&
        route?.isCurrent != false &&
        path == AppRoutes.home &&
        !innerShellNavigatorCanPop(router);

    return BackButtonListener(
      onBackButtonPressed: () => _handleBack(context),
      child: PopScope(
        canPop: allowExit,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop || _handling) return;
          unawaited(_handleBack(context));
        },
        child: widget.child,
      ),
    );
  }

  Future<bool> _handleBack(BuildContext context) async {
    if (_handling) return true;
    _handling = true;
    try {
      return await runMobileShellBackAction(
        context,
        onBeforeHome: widget.onBeforeHome,
      );
    } finally {
      _handling = false;
    }
  }
}

final _mobileExitBackGuard = _MobileExitBackGuard();

class _MobileExitBackGuard {
  DateTime? _lastPress;
  static const _confirmWindow = Duration(seconds: 2);

  void reset() => _lastPress = null;

  /// `true` = event consumed; `false` = allow platform default (rare).
  bool consumeOrConfirmExit(BuildContext context) {
    final now = DateTime.now();
    final secondPress =
        _lastPress != null && now.difference(_lastPress!) < _confirmWindow;
    if (secondPress) {
      _lastPress = null;
      unawaited(SystemNavigator.pop());
      return true;
    }

    _lastPress = now;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.clearSnackBars();
    messenger?.showSnackBar(
      const SnackBar(
        content: Text('Press back again to exit'),
        duration: _confirmWindow,
        behavior: SnackBarBehavior.floating,
      ),
    );
    return true;
  }
}

/// Pops the innermost route GoRouter can pop (nested shell stacks, pushed pages).
Future<bool> popInnerShellNavigators(GoRouter router) async {
  if (!router.canPop()) return false;
  router.pop();
  return true;
}

/// Pops a nested shell navigator (deepest stack with pages first).
///
/// Settings lives in a nested shell; [GoRouter.pop] alone sometimes does not
/// dismiss the overlay that [context.push] added on mobile.
Future<bool> popShellRouteNavigators(GoRouter router) async {
  final matches = router.routerDelegate.currentConfiguration.matches;
  if (matches.isEmpty) return popInnerShellNavigators(router);

  final branch = <ShellRouteMatch>[];
  RouteMatchBase? walker = matches.last;
  while (walker is ShellRouteMatch) {
    branch.add(walker);
    if (walker.matches.isEmpty) break;
    walker = walker.matches.last;
  }

  for (var i = branch.length - 1; i >= 0; i--) {
    final nav = branch[i].navigatorKey.currentState;
    if (nav != null && nav.canPop()) {
      nav.pop();
      return true;
    }
  }
  return popInnerShellNavigators(router);
}

bool innerShellNavigatorCanPop(GoRouter router) {
  final matches = router.routerDelegate.currentConfiguration.matches;
  if (matches.isEmpty) return false;

  var walker = matches.last;
  while (walker is ShellRouteMatch) {
    if (walker.navigatorKey.currentState?.canPop() ?? false) return true;
    if (walker.matches.isEmpty) break;
    walker = walker.matches.last;
  }
  return false;
}

/// Mobile settings hub back — returns to [AppRoutes.home].
///
/// Settings is opened with `push` from Home but lives under a nested shell whose
/// pages are empty placeholders. Try popping shell navigators first; if still
/// on the hub, `go(home)` matches bottom-tab navigation.
Future<void> navigateBackFromMobileSettingsHub(BuildContext context) async {
  final router = GoRouter.of(context);
  if (await popShellRouteNavigators(router)) return;
  if (!context.mounted) return;
  router.go(AppRoutes.home);
}

Future<void> navigateBackFromMobileSettingsSection(BuildContext context) async {
  if (!context.mounted) return;
  context.go(AppRoutes.settingsMenu);
}

Future<void> navigateBackFromMobileSettingsRoute(BuildContext context) async {
  final router = GoRouter.of(context);
  final path = router.state.uri.path;

  if (path == AppRoutes.settingsMenu || path == AppRoutes.settingsPreferences) {
    await navigateBackFromMobileSettingsHub(context);
    return;
  }

  if (SettingsSubRoutes.isConfigSectionPath(path)) {
    await navigateBackFromMobileSettingsSection(context);
    return;
  }

  if (path.startsWith('${AppRoutes.settings}/')) {
    if (await popShellRouteNavigators(router)) return;
    if (!context.mounted) return;
    router.go(AppRoutes.settingsPreferences);
    return;
  }

  await navigateBackFromMobileSettingsHub(context);
}
