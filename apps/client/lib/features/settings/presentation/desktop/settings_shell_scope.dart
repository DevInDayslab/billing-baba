import 'package:billing_baba/features/settings/presentation/desktop/desktop_settings_layout.dart';
import 'package:billing_baba/features/settings/presentation/desktop/settings_section_host.dart';
import 'package:billing_baba/features/settings/presentation/mobile/mobile_settings_layout.dart';
import 'package:billing_baba/shared/widgets/adaptive_page.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Stable shell root so GoRouter can refresh [path] without remounting settings UI.
class SettingsShellScope extends StatefulWidget {
  const SettingsShellScope({super.key});

  static const scopeKey = ValueKey<String>('settings-shell-scope');

  @override
  State<SettingsShellScope> createState() => _SettingsShellScopeState();
}

class _SettingsShellScopeState extends State<SettingsShellScope> {
  @override
  Widget build(BuildContext context) {
    final router = GoRouter.of(context);

    // ShellRoute builders do not always rebuild when only the nested settings
    // navigator changes; listen to the delegate so section chrome tracks the URL.
    return ListenableBuilder(
      listenable: router.routerDelegate,
      builder: (context, _) {
        final path = router.state.uri.path;
        final section = SettingsSectionHost(
          key: SettingsSectionHost.hostKey,
          path: path,
        );

        return AdaptivePage(
          desktop: DesktopSettingsLayout(
            key: const ValueKey('desktop-settings-layout'),
            child: section,
          ),
          mobile: MobileSettingsLayout(
            key: const ValueKey('mobile-settings-layout'),
            child: section,
          ),
        );
      },
    );
  }
}
