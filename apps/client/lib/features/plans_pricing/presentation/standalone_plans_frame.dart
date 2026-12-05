import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Plans & Pricing without the app shell, for an account that has not opened a
/// company yet.
class StandalonePlansFrame extends StatelessWidget {
  const StandalonePlansFrame({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // The mobile pages bring their own app bar and back button.
    if (!AppPlatform.current.isDesktop) return child;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: BackButton(
          onPressed: () => context.go(AppRoutes.businessList),
        ),
        title: const Text('Plans & Pricing'),
      ),
      body: child,
    );
  }
}
