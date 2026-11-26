import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/settings/presentation/desktop/about_settings_tab.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// The About screen on its own, with no shell or other settings, so it can be
/// opened without signing in.
class PublicAboutPage extends StatelessWidget {
  const PublicAboutPage({super.key});

  // The router redirect sends this on to wherever the auth state belongs.
  void _back(BuildContext context) => context.go(AppRoutes.login);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back(context);
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          leading: BackButton(onPressed: () => _back(context)),
          title: const Text('About'),
        ),
        body: const SafeArea(child: AboutSettingsTab()),
      ),
    );
  }
}
