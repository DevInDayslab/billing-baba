import 'dart:async';

import 'package:billing_baba/core/logging/logging_service.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_providers.dart';
import 'package:billing_baba/features/app_lock/application/device_passcode_provider.dart';
import 'package:billing_baba/features/app_lock/data/app_lock_repository.dart';
import 'package:billing_baba/features/app_lock/domain/app_lock_state.dart';
import 'package:billing_baba/features/app_lock/domain/device_passcode_settings.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _maxAttempts = 5;
const _cooldownDuration = Duration(seconds: 30);

/// Shared app lock controller — gates UI only; sync and background work continue.
class AppLockController extends Notifier<AppLockState> {
  var _syncGeneration = 0;

  /// Protected company a company-list action may currently use.
  String? _grantedBusinessId;
  var _accessTicket = 0;
  var _hasTemporaryAccess = false;

  @override
  AppLockState build() {
    ref.listen(devicePasscodeProvider, (_, _) {
      unawaited(syncWithSettings());
    });
    ref.listen(authProvider, (_, _) {
      unawaited(syncWithSettings());
    });
    Future.microtask(syncWithSettings);
    final businessId = sessionBusinessId(ref.read(authProvider));
    return businessId == null
        ? const AppLockState()
        : AppLockState(
            status: AppLockStatus.checking,
            businessId: businessId,
          );
  }

  Future<void> syncWithSettings() async {
    final generation = ++_syncGeneration;
    final auth = ref.read(authProvider);
    if (auth.status != AuthStatus.authenticated) {
      state = const AppLockState();
      return;
    }

    final sessionId = sessionBusinessId(auth);
    if (sessionId != null) {
      if (sessionId == _grantedBusinessId) {
        state = AppLockState(
          status: AppLockStatus.unlocked,
          businessId: sessionId,
        );
        return;
      }
      // Must happen before the first await: the new company's screens must not
      // show while its setting is being read.
      if (state.businessId != sessionId) {
        state = AppLockState(
          status: AppLockStatus.checking,
          businessId: sessionId,
        );
      }
    }

    final DevicePasscodeSettings settings;
    final String businessId;
    try {
      if (sessionId != null) {
        final repo = await ref.read(appLockRepositoryFactoryProvider)(
          sessionId,
        );
        final legacy = ref.read(legacyPasscodeSettingsProvider);
        settings = await repo.loadSettings(legacy: () => legacy(sessionId));
        businessId = sessionId;
      } else {
        // Prefer the value already loaded: inside a change listener, `.future`
        // can still hold the previous one.
        final current = ref.read(devicePasscodeProvider);
        settings =
            current is AsyncData<DevicePasscodeSettings> && !current.isLoading
            ? current.value
            : await ref.read(devicePasscodeProvider.future);
        businessId = (await ref.read(
          appLockRepositoryProvider.future,
        )).businessId;
      }
    } on Object catch (error, stackTrace) {
      LoggingService.instance.error(
        'App lock: could not read the passcode setting',
        error,
        stackTrace,
      );
      if (generation == _syncGeneration &&
          state.status == AppLockStatus.checking) {
        state = state.copyWith(status: AppLockStatus.locked);
      }
      return;
    }
    // A newer sync has started; its result wins.
    if (generation != _syncGeneration) return;
    // The company is briefly unknown while switching or reloading. Keep the
    // gate as it is instead of dropping it.
    if (businessId.isEmpty) return;
    if (!settings.appLock) {
      state = AppLockState(businessId: businessId);
      return;
    }

    final isSameCompany = state.businessId == businessId;
    if (state.status == AppLockStatus.unlocked && isSameCompany) {
      return;
    }

    state = state.copyWith(
      status: AppLockStatus.locked,
      businessId: businessId,
      clearError: true,
    );
  }

  /// Starts a company-list action. [verifiedBusinessId] is a protected company
  /// whose passcode was just entered, so the lock screen must not cover the
  /// action. Returns null while another action is still running.
  int? beginTemporaryAccess(String? verifiedBusinessId) {
    if (_hasTemporaryAccess) return null;
    _hasTemporaryAccess = true;
    _grantedBusinessId = verifiedBusinessId;
    return ++_accessTicket;
  }

  /// Ends the action. False when a company was opened meanwhile, which then
  /// owns the session.
  bool endTemporaryAccess(int ticket) {
    if (ticket != _accessTicket) return false;
    _hasTemporaryAccess = false;
    _grantedBusinessId = null;
    return true;
  }

  /// Call when the user opens a company: a running action loses its access and
  /// the passcode is asked for again.
  void cancelTemporaryAccess() {
    final wasGranted = _grantedBusinessId != null;
    _accessTicket++;
    _hasTemporaryAccess = false;
    _grantedBusinessId = null;
    if (wasGranted) lock();
  }

  void lock() {
    _grantedBusinessId = null;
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
  /// [repository] checks another company's passcode than the current one.
  Future<bool> submitPin(String pin, {AppLockRepository? repository}) async {
    if (state.isInCooldown) {
      state = state.copyWith(
        errorMessage: _cooldownMessage(state.cooldownSecondsRemaining),
      );
      return false;
    }

    final AppLockRepository repo =
        repository ?? await ref.read(appLockRepositoryProvider.future);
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

final appLockProvider = NotifierProvider<AppLockController, AppLockState>(
  AppLockController.new,
);

/// Alias used by transaction passcode prompts.
final appLockControllerProvider = appLockProvider;
