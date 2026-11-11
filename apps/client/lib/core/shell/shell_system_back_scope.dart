import 'dart:async';

import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/features/settings/models/settings_sub_route.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Keeps the system back button inside the signed-in shell.
///
/// Bottom-nav sections are sibling routes (`go`), so the shell navigator has
/// nothing to pop and Android would otherwise finish the activity. Back closes
/// a stacked page when one exists, otherwise returns to Home. The app can
/// leave only from [AppRoutes.home].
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

  bool _isHome(String path) => path == AppRoutes.home;

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.of(context);
    final route = ModalRoute.of(context);
    final allowExit =
        route?.isCurrent != false &&
        _isHome(router.state.uri.path) &&
        !_shellNavigatorCanPop(router);

    return BackButtonListener(
      onBackButtonPressed: () => _handleBack(context),
      child: PopScope(
        canPop: allowExit,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop || _handling) return;
          // Fallback when the back dispatcher does not reach [BackButtonListener]
          // (some desktop/system pops only consult [PopScope]).
          unawaited(_handleBack(context));
        },
        child: widget.child,
      ),
    );
  }

  /// Returns true when the event was consumed.
  Future<bool> _handleBack(BuildContext context) async {
    if (_handling) return true;
    _handling = true;
    try {
      return await _handleBackOnce(context);
    } finally {
      _handling = false;
    }
  }

  Future<bool> _handleBackOnce(BuildContext context) async {
    final router = GoRouter.of(context);
    final path = router.state.uri.path;

    // A dialog or sheet above the shell should close before tab navigation.
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      final root = router.routerDelegate.navigatorKey.currentState;
      if (root != null && root.canPop()) {
        root.pop();
        return true;
      }
    }

    if (path.startsWith('${AppRoutes.settings}/') || path == AppRoutes.settings) {
      await navigateBackFromMobileSettingsRoute(context);
      return true;
    }

    if (await _maybePopShell(router)) return true;

    if (_isHome(path)) return false;

    widget.onBeforeHome?.call();
    router.go(AppRoutes.home);
    return true;
  }

  /// Pops a page pushed inside the shell. [GoRouter.pop] is not used here:
  /// with a single shell match it pops the shell itself and leaves the app.
  Future<bool> _maybePopShell(GoRouter router) async {
    return popInnerShellNavigators(router);
  }

  bool _shellNavigatorCanPop(GoRouter router) {
    return innerShellNavigatorCanPop(router);
  }
}

/// Pops the innermost route GoRouter can pop (nested shell stacks, pushed pages).
Future<bool> popInnerShellNavigators(GoRouter router) async {
  if (!router.canPop()) return false;
  router.pop();
  return true;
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
/// pages are empty placeholders; `pop` often does not leave the hub. `go(home)`
/// matches bottom-tab navigation and reliably restores the home screen.
Future<void> navigateBackFromMobileSettingsHub(BuildContext context) async {
  if (!context.mounted) return;
  GoRouter.of(context).go(AppRoutes.home);
}

/// Mobile settings section back — returns to the section menu list.
///
/// Settings sections are selected with `go` (URL-driven shell). Prefer `go`
/// over `pop` so [SettingsShellScope] and layout chrome always match the location.
Future<void> navigateBackFromMobileSettingsSection(BuildContext context) async {
  if (!context.mounted) return;
  context.go(AppRoutes.settingsMenu);
}

/// Settings app-bar back: hub vs section vs other pushed settings pages.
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
    if (router.canPop()) {
      router.pop();
      return;
    }
    if (!context.mounted) return;
    router.go(AppRoutes.settingsPreferences);
    return;
  }

  await navigateBackFromMobileSettingsHub(context);
}
