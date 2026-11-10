/// UI gate for app-wide passcode lock (synced flag + per-device PIN hash).
enum AppLockStatus {
  /// Passcode off or user not in an authenticated company session.
  disabled,

  /// Passcode on and UI is gated until the correct PIN is entered.
  locked,

  /// User entered the correct PIN this session (until next lock trigger).
  unlocked,

  /// Synced flag is on but this device has no PIN stored yet.
  needsSetup,
}

class AppLockState {
  const AppLockState({
    this.status = AppLockStatus.disabled,
    this.failedAttempts = 0,
    this.cooldownUntil,
    this.isProcessing = false,
    this.errorMessage,
  });

  final AppLockStatus status;
  final int failedAttempts;
  final DateTime? cooldownUntil;
  final bool isProcessing;
  final String? errorMessage;

  bool get isGating =>
      status == AppLockStatus.locked || status == AppLockStatus.needsSetup;

  bool get isInCooldown {
    final until = cooldownUntil;
    if (until == null) return false;
    return DateTime.now().isBefore(until);
  }

  int? get cooldownSecondsRemaining {
    final until = cooldownUntil;
    if (until == null) return null;
    final diff = until.difference(DateTime.now()).inSeconds;
    return diff > 0 ? diff : null;
  }

  AppLockState copyWith({
    AppLockStatus? status,
    int? failedAttempts,
    DateTime? cooldownUntil,
    bool clearCooldown = false,
    bool? isProcessing,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AppLockState(
      status: status ?? this.status,
      failedAttempts: failedAttempts ?? this.failedAttempts,
      cooldownUntil: clearCooldown ? null : cooldownUntil ?? this.cooldownUntil,
      isProcessing: isProcessing ?? this.isProcessing,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
    );
  }
}
