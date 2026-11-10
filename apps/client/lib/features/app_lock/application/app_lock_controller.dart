import 'dart:async';

import 'package:billing_baba/features/app_lock/application/app_lock_providers.dart';
import 'package:billing_baba/features/app_lock/domain/app_lock_state.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/settings/application/general_settings_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _maxAttempts = 5;
const _cooldownDuration = Duration(seconds: 30);

/// Shared app lock controller — gates UI only; sync and background work continue.
class AppLockController extends Notifier<AppLockState> {
  @override
  AppLockState build() {
    ref.listen(generalSettingsProvider, (_, __) {
      unawaited(syncWithSettings());
    });
    ref.listen(currentBusinessProvider, (_, __) {
      unawaited(syncWithSettings());
    });
    ref.listen(authProvider, (_, __) {
      unawaited(syncWithSettings());
    });
    Future.microtask(syncWithSettings);
    return const AppLockState(status: AppLockStatus.disabled);
  }

  Future<void> syncWithSettings() async {
    final auth = ref.read(authProvider);
    if (auth.status != AuthStatus.authenticated) {
      state = const AppLockState(status: AppLockStatus.disabled);
      return;
    }

    final enabled =
        ref.read(generalSettingsProvider).value?.enablePasscode ?? false;
    if (!enabled) {
      state = const AppLockState(status: AppLockStatus.disabled);
      return;
    }

    final repo = await ref.read(appLockRepositoryProvider.future);
    final hasHash = await repo.hasPinHash();
    if (!hasHash) {
      state = state.copyWith(
        status: AppLockStatus.needsSetup,
        clearError: true,
        clearCooldown: true,
        failedAttempts: 0,
      );
      return;
    }

    if (state.status == AppLockStatus.unlocked) {
      return;
    }

    state = state.copyWith(
      status: AppLockStatus.locked,
      clearError: true,
    );
  }

  void lock() {
    final enabled =
        ref.read(generalSettingsProvider).value?.enablePasscode ?? false;
    if (!enabled) return;
    if (state.status == AppLockStatus.needsSetup) return;
    if (state.status == AppLockStatus.disabled) return;
    state = state.copyWith(
      status: AppLockStatus.locked,
      clearError: true,
    );
  }

  Future<bool> tryUnlock(String pin) async {
    if (state.isInCooldown) {
      state = state.copyWith(
        errorMessage: 'Too many attempts. Try again in a moment.',
      );
      return false;
    }

    state = state.copyWith(isProcessing: true, clearError: true);
    try {
      final repo = await ref.read(appLockRepositoryProvider.future);
      final ok = await repo.verifyPin(pin);
      if (ok) {
        state = const AppLockState(
          status: AppLockStatus.unlocked,
          failedAttempts: 0,
        );
        return true;
      }

      final attempts = state.failedAttempts + 1;
      if (attempts >= _maxAttempts) {
        state = AppLockState(
          status: AppLockStatus.locked,
          failedAttempts: 0,
          cooldownUntil: DateTime.now().add(_cooldownDuration),
          errorMessage: 'Too many attempts. Wait 30 seconds.',
        );
      } else {
        state = state.copyWith(
          status: AppLockStatus.locked,
          failedAttempts: attempts,
          isProcessing: false,
          errorMessage: 'Incorrect passcode',
        );
      }
      return false;
    } finally {
      if (state.isProcessing) {
        state = state.copyWith(isProcessing: false);
      }
    }
  }

  Future<void> saveLocalPin(String pin) async {
    final repo = await ref.read(appLockRepositoryProvider.future);
    await repo.savePin(pin);
    state = const AppLockState(status: AppLockStatus.unlocked);
  }

  Future<void> clearLocalPin() async {
    final repo = await ref.read(appLockRepositoryProvider.future);
    await repo.clearPin();
    await syncWithSettings();
  }

  void resetAttemptCounter() {
    state = state.copyWith(
      failedAttempts: 0,
      clearCooldown: true,
      clearError: true,
    );
  }

  Future<void> completeForgotPinReset() async {
    await clearLocalPin();
    state = state.copyWith(status: AppLockStatus.needsSetup);
  }

  void markUnlocked() {
    state = const AppLockState(status: AppLockStatus.unlocked);
  }

  /// PIN check for transaction prompts — does not unlock the app shell.
  Future<bool> submitPin(String pin) async {
    if (state.isInCooldown) {
      state = state.copyWith(
        errorMessage: _cooldownMessage(state.cooldownSecondsRemaining),
      );
      return false;
    }

    final repo = await ref.read(appLockRepositoryProvider.future);
    final ok = await repo.verifyPin(pin);
    if (ok) {
      state = state.copyWith(
        failedAttempts: 0,
        clearCooldown: true,
        clearError: true,
      );
      return true;
    }

    final attempts = state.failedAttempts + 1;
    final preservedStatus = state.status;
    if (attempts >= _maxAttempts) {
      state = AppLockState(
        status: preservedStatus,
        failedAttempts: 0,
        cooldownUntil: DateTime.now().add(_cooldownDuration),
        errorMessage:
            'Too many attempts. Wait ${_cooldownDuration.inSeconds} seconds.',
      );
      return false;
    }

    state = state.copyWith(
      failedAttempts: attempts,
      errorMessage:
          'Incorrect passcode (${_maxAttempts - attempts} attempts left)',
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
      return _cooldownMessage(state.cooldownSecondsRemaining);
    }
    return state.errorMessage;
  }

  static String _cooldownMessage(int? secondsRemaining) {
    final secs = secondsRemaining ?? _cooldownDuration.inSeconds;
    return 'Too many attempts. Try again in $secs seconds.';
  }
}

final appLockProvider =
    NotifierProvider<AppLockController, AppLockState>(AppLockController.new);

/// Alias used by transaction passcode prompts.
final appLockControllerProvider = appLockProvider;
