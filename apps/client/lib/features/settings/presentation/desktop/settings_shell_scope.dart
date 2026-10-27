import 'package:billing_baba/features/settings/presentation/desktop/desktop_settings_layout.dart';
import 'package:billing_baba/features/settings/presentation/desktop/settings_section_host.dart';
import 'package:billing_baba/features/settings/presentation/mobile/mobile_settings_layout.dart';
import 'package:billing_baba/shared/widgets/adaptive_page.dart';
import 'package:flutter/widgets.dart';

/// Stable shell root so GoRouter can refresh [path] without remounting settings UI.
class SettingsShellScope extends StatefulWidget {
  const SettingsShellScope({
    required this.path,
    super.key,
  });

  final String path;

  static const scopeKey = ValueKey<String>('settings-shell-scope');

  @override
  State<SettingsShellScope> createState() => _SettingsShellScopeState();
}

class _SettingsShellScopeState extends State<SettingsShellScope> {
  @override
  Widget build(BuildContext context) {
    final section = SettingsSectionHost(
      key: SettingsSectionHost.hostKey,
      path: widget.path,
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
  }
}
