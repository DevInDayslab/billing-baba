import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Keeps the system back button inside the signed-in shell.
///
/// Section screens are sibling routes (`go`), so the navigator stack is empty
/// and Android would otherwise leave the app. Back returns to Home first.
/// Leaving the app is only possible from [AppRoutes.home].
class ShellSystemBackScope extends StatelessWidget {
  const ShellSystemBackScope({
    required this.child,
    this.onBeforeHome,
    super.key,
  });

  final Widget child;

  /// Runs once, just before navigation to Home (for example resetting the
  /// mobile home view).
  final VoidCallback? onBeforeHome;

  bool _isHome(String path) => path == AppRoutes.home;

  @override
  Widget build(BuildContext context) {
    final path = GoRouterState.of(context).uri.path;
    final atHomeRoot = _isHome(path) && !GoRouter.of(context).canPop();

    return PopScope(
      canPop: atHomeRoot,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;

        final router = GoRouter.of(context);
        if (router.canPop()) {
          router.pop();
          return;
        }

        if (_isHome(router.state.uri.path)) return;

        final pathAtIntercept = router.state.uri.path;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          final current = GoRouter.of(context);
          // A page-level PopScope may have opened a confirm dialog or moved
          // to another route in the same back press.
          if (current.state.uri.path != pathAtIntercept) return;
          if (current.canPop()) return;
          if (_isHome(current.state.uri.path)) return;
          onBeforeHome?.call();
          current.go(AppRoutes.home);
        });
      },
      child: child,
    );
  }
}
