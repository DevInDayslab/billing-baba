import 'dart:async';

import 'package:billing_baba/features/app_lock/application/app_lock_providers.dart';
import 'package:billing_baba/features/app_lock/application/device_passcode_provider.dart';
import 'package:billing_baba/features/app_lock/domain/app_lock_state.dart';
import 'package:billing_baba/features/app_lock/domain/device_passcode_settings.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _maxAttempts = 5;
const _cooldownDuration = Duration(seconds: 30);

/// Shared app lock controller — gates UI only; sync and background work continue.
class AppLockController extends Notifier<AppLockState> {
  var _syncGeneration = 0;

  @override
  AppLockState build() {
    ref.listen(devicePasscodeProvider, (_, _) {
      unawaited(syncWithSettings());
    });
    ref.listen(authProvider, (_, _) {
      unawaited(syncWithSettings());
    });
    Future.microtask(syncWithSettings);
    return const AppLockState(status: AppLockStatus.disabled);
  }

  Future<void> syncWithSettings() async {
    final generation = ++_syncGeneration;
    final auth = ref.read(authProvider);
    if (auth.status != AuthStatus.authenticated) {
      state = const AppLockState(status: AppLockStatus.disabled);
      return;
    }

    // Prefer the value already loaded: inside a change listener, `.future` can
    // still hold the previous one.
    final current = ref.read(devicePasscodeProvider);
    final settings = current is AsyncData<DevicePasscodeSettings> &&
            !current.isLoading
        ? current.value
        : await ref.read(devicePasscodeProvider.future);
    final repo = await ref.read(appLockRepositoryProvider.future);
    // A newer sync has started; its result wins.
    if (generation != _syncGeneration) return;
    // The company is briefly unknown while switching or reloading. Keep the
    // gate as it is instead of dropping it.
    if (repo.businessId.isEmpty) return;
    if (!settings.appLock) {
      state = const AppLockState(status: AppLockStatus.disabled);
      return;
    }

    final isSameCompany = state.businessId == repo.businessId;
    if (state.status == AppLockStatus.unlocked && isSameCompany) {
      return;
    }

    state = state.copyWith(
      status: AppLockStatus.locked,
      businessId: repo.businessId,
      clearError: true,
    );
  }

  void lock() {
    if (state.status != AppLockStatus.unlocked) return;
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
        state = AppLockState(
          status: AppLockStatus.unlocked,
          businessId: repo.businessId,
        );
        return true;
      }

      final attempts = state.failedAttempts + 1;
      if (attempts >= _maxAttempts) {
        state = AppLockState(
          status: AppLockStatus.locked,
          businessId: repo.businessId,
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

  void resetAttemptCounter() {
    state = state.copyWith(
      failedAttempts: 0,
      clearCooldown: true,
      clearError: true,
    );
  }

  void markUnlocked() {
    final repo = ref.read(appLockRepositoryProvider).value;
    state = AppLockState(
      status: AppLockStatus.unlocked,
      businessId: repo?.businessId ?? '',
    );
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
        businessId: state.businessId,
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
