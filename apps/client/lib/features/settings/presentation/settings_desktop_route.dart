import 'package:billing_baba/features/settings/presentation/desktop/desktop_settings_layout.dart';
import 'package:billing_baba/features/settings/presentation/desktop/settings_shell_scope.dart';
import 'package:billing_baba/features/settings/presentation/mobile/mobile_settings_layout.dart';
import 'package:billing_baba/shared/widgets/adaptive_page.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Shared settings shell — layout + section host live here so sibling route
/// changes only update the URL, not remount the whole settings tree.
Widget settingsShell(
  BuildContext context,
  GoRouterState state,
  Widget child,
) {
  return SettingsShellScope(
    key: SettingsShellScope.scopeKey,
    path: state.uri.path,
  );
}

/// Wraps a settings section for desktop with the shared left nav panel.
Widget settingsDesktopRoute(Widget child) {
  return AdaptivePage(
    desktop: DesktopSettingsLayout(child: child),
    mobile: MobileSettingsLayout(child: child),
  );
}
