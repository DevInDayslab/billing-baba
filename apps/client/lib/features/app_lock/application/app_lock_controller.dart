import 'package:billing_baba/features/app_lock/application/app_lock_providers.dart';
import 'package:billing_baba/features/app_lock/domain/app_lock_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final appLockControllerProvider =
    NotifierProvider<AppLockController, AppLockState>(AppLockController.new);

/// Shared PIN attempt tracking for app lock and transaction passcode prompts.
class AppLockController extends Notifier<AppLockState> {
  @override
  AppLockState build() => const AppLockState();

  Future<bool> submitPin(String pin) async {
    if (state.isInCooldown) {
      state = state.copyWith(
        errorMessage: _cooldownMessage(state.cooldownRemaining),
      );
      return false;
    }

    final repo = await ref.read(appLockRepositoryProvider.future);
    final ok = await repo.verifyPin(pin);
    if (ok) {
      state = const AppLockState();
      return true;
    }

    final attempts = state.failedAttempts + 1;
    if (attempts >= AppLockState.maxFailedAttempts) {
      state = AppLockState(
        failedAttempts: 0,
        cooldownUntil: DateTime.now().add(AppLockState.cooldownDuration),
        errorMessage:
            'Too many attempts. Wait ${AppLockState.cooldownDuration.inSeconds} seconds.',
      );
      return false;
    }

    state = state.copyWith(
      failedAttempts: attempts,
      errorMessage: 'Incorrect passcode (${AppLockState.maxFailedAttempts - attempts} attempts left)',
    );
    return false;
  }

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(clearError: true);
    }
  }

  String? get blockingMessage {
    if (state.isInCooldown) {
      return _cooldownMessage(state.cooldownRemaining);
    }
    return state.errorMessage;
  }

  static String _cooldownMessage(Duration? remaining) {
    final secs = remaining?.inSeconds ?? AppLockState.cooldownDuration.inSeconds;
    return 'Too many attempts. Try again in $secs seconds.';
  }
}
