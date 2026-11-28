import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Signed-out entry to the About screen, where the app can be updated.
class AboutLinkButton extends StatelessWidget {
  const AboutLinkButton({super.key});

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: () => context.go(AppRoutes.about),
      icon: const Icon(Icons.info_outline, size: 18),
      label: const Text('About & updates'),
    );
  }
}
