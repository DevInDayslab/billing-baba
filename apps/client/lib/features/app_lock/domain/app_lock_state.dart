/// UI gate for the app-wide passcode lock (a per-device setting).
enum AppLockStatus {
  /// App lock off on this device, or user not in an authenticated session.
  disabled,

  /// A company was just entered and its setting is not read yet. UI is covered.
  checking,

  /// App lock on and UI is gated until the correct PIN is entered.
  locked,

  /// User entered the correct PIN this session (until next lock trigger).
  unlocked,
}

class AppLockState {
  const AppLockState({
    this.status = AppLockStatus.disabled,
    this.businessId = '',
    this.failedAttempts = 0,
    this.cooldownUntil,
    this.isProcessing = false,
    this.errorMessage,
  });

  final AppLockStatus status;

  /// Company that [status] applies to. Unlocking one never unlocks another.
  final String businessId;
  final int failedAttempts;
  final DateTime? cooldownUntil;
  final bool isProcessing;
  final String? errorMessage;

  /// True while the app underneath must be neither seen nor used.
  bool get isGating =>
      status == AppLockStatus.locked || status == AppLockStatus.checking;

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
    String? businessId,
    int? failedAttempts,
    DateTime? cooldownUntil,
    bool clearCooldown = false,
    bool? isProcessing,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AppLockState(
      status: status ?? this.status,
      businessId: businessId ?? this.businessId,
      failedAttempts: failedAttempts ?? this.failedAttempts,
      cooldownUntil: clearCooldown ? null : cooldownUntil ?? this.cooldownUntil,
      isProcessing: isProcessing ?? this.isProcessing,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
    );
  }
}
