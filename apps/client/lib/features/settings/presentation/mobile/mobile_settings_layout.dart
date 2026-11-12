import 'dart:async';

import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/shell/shell_system_back_scope.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/settings/models/settings_sub_route.dart';
import 'package:billing_baba/features/settings/presentation/mobile/mobile_settings_sections_menu.dart';
import 'package:billing_baba/features/settings/presentation/settings_scroll_insets.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_app_bar.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_bottom_navigation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Mobile settings shell — section menu or full-screen section content.
class MobileSettingsLayout extends StatelessWidget {
  const MobileSettingsLayout({
    required this.child,
    super.key,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.of(context);
    final path = router.state.uri.path;

    // Menu hub already provides its own scaffold and title.
    if (path == AppRoutes.settingsPreferences ||
        path == AppRoutes.settingsIntegrationsNazdikwala) {
      return child;
    }

    final bottomPadding = MobileBottomNavigation.contentBottomPadding(context);

    if (path == AppRoutes.settingsMenu) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: MobileAppBar(
          title: 'Settings',
          showBackButton: true,
          onBack: () => unawaited(navigateBackFromMobileSettingsHub(context)),
          showBusinessHeader: false,
          showNotification: false,
          showSettings: false,
        ),
        body: const MobileSettingsSectionsMenu(),
      );
    }

    final sectionTitle = SettingsSubRoutes.titleForRoute(path);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: MobileAppBar(
        title: sectionTitle,
        showBackButton: true,
        showBusinessHeader: false,
        showNotification: false,
        showSettings: false,
        onBack: () =>
            unawaited(navigateBackFromMobileSettingsSection(context)),
      ),
      body: ColoredBox(
        color: AppColors.background,
        child: SettingsScrollInsets(
          bottom: bottomPadding,
          child: child,
        ),
      ),
    );
  }
}
