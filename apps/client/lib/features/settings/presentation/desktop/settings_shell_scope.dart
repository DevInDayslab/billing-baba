import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/features/settings/presentation/desktop/desktop_settings_layout.dart';
import 'package:billing_baba/features/settings/presentation/desktop/settings_section_host.dart';
import 'package:billing_baba/features/settings/presentation/mobile/mobile_settings_layout.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Stable shell root so GoRouter can refresh the active path without remounting settings UI.
class SettingsShellScope extends StatefulWidget {
  const SettingsShellScope({super.key});

  static const scopeKey = ValueKey<String>('settings-shell-scope');

  @override
  State<SettingsShellScope> createState() => _SettingsShellScopeState();
}

class _SettingsShellScopeState extends State<SettingsShellScope> {
  GoRouterDelegate? _routerDelegate;
  String? _lastPath;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _lastPath = GoRouterState.of(context).uri.path;
    _attachRouterDelegateListener();
  }

  @override
  void dispose() {
    _routerDelegate?.removeListener(_onRouterDelegateChanged);
    super.dispose();
  }

  void _attachRouterDelegateListener() {
    final delegate = GoRouter.of(context).routerDelegate;
    if (identical(_routerDelegate, delegate)) return;
    _routerDelegate?.removeListener(_onRouterDelegateChanged);
    _routerDelegate = delegate;
    delegate.addListener(_onRouterDelegateChanged);
  }

  void _onRouterDelegateChanged() {
    if (!mounted) return;
    final path = GoRouter.of(context).state.uri.path;
    if (path == _lastPath) return;
    _lastPath = path;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final path = GoRouterState.of(context).uri.path;
    _lastPath = path;

    if (AppPlatform.current.isDesktop) {
      return DesktopSettingsLayout(
        key: const ValueKey('desktop-settings-layout'),
        child: SettingsSectionHost(
          key: SettingsSectionHost.hostKey,
          path: path,
        ),
      );
    }

    // No fixed section [hostKey] on mobile — it conflicted with GoRouter's nested
    // shell navigator ([GlobalObjectKey] on [PopScope]) during route changes.
    return MobileSettingsLayout(
      key: const ValueKey('mobile-settings-layout'),
      child: SettingsSectionHost(path: path),
    );
  }
}
