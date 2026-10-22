import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/settings/presentation/mobile/mobile_settings_category_nav.dart';
import 'package:billing_baba/features/settings/presentation/settings_scroll_insets.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_app_bar.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_bottom_navigation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Mobile settings shell — app bar, category strip, and section content.
///
/// Uses the same app bar + bottom-nav padding pattern as the mobile Reports hub.
class MobileSettingsLayout extends StatelessWidget {
  const MobileSettingsLayout({
    required this.child,
    super.key,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final path = GoRouterState.of(context).uri.path;
    // Menu hub already provides its own scaffold and title.
    if (path == AppRoutes.settingsPreferences) {
      return child;
    }

    final bottomPadding = MobileBottomNavigation.contentBottomPadding(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: MobileAppBar(
        title: 'Settings',
        showBackButton: Navigator.canPop(context),
        showBusinessHeader: false,
        showNotification: false,
        showSettings: false,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const MobileSettingsCategoryNav(),
          Expanded(
            child: ColoredBox(
              color: AppColors.background,
              child: SettingsScrollInsets(
                bottom: bottomPadding,
                child: child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
