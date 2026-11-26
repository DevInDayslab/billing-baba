import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:billing_baba/features/app_lock/presentation/app_lock_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Full-screen gate above the router — blocks UI only.
class AppLockOverlay extends ConsumerWidget {
  const AppLockOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isGating = ref.watch(appLockProvider.select((s) => s.isGating));
    if (!isGating) return const SizedBox.shrink();

    return Positioned.fill(
      // The gate is outside the app navigator, so it needs its own Overlay
      // for text fields.
      child: Overlay.wrap(child: const AppLockScreen()),
    );
  }
}

/// Keeps the keyboard away from the app underneath while the gate is up.
class AppLockFocusGuard extends ConsumerWidget {
  const AppLockFocusGuard({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isGating = ref.watch(appLockProvider.select((s) => s.isGating));
    return ExcludeFocus(excluding: isGating, child: child);
  }
}
