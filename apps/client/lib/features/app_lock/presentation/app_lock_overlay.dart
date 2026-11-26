import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:billing_baba/features/app_lock/presentation/app_lock_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Full-screen gate above the router — blocks UI only.
class AppLockOverlay extends ConsumerWidget {
  const AppLockOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lock = ref.watch(appLockProvider);
    if (!lock.isGating) return const SizedBox.shrink();

    return Positioned.fill(
      child: IgnorePointer(
        ignoring: false,
        child: ColoredBox(
          color: Colors.black.withValues(alpha: 0.02),
          // This overlay sits beside the router, so it has no Navigator
          // ancestor. Its own Navigator lets the lock screen open the PIN
          // setup / forgot-PIN dialogs on top of the gate.
          child: HeroControllerScope.none(
            child: Navigator(
              pages: [
                MaterialPage<void>(
                  key: const ValueKey('app-lock'),
                  child: AppLockScreen(mode: lock.status),
                ),
              ],
              onDidRemovePage: (_) {},
            ),
          ),
        ),
      ),
    );
  }
}
