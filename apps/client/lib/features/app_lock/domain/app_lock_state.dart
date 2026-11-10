class AppLockState {
  const AppLockState({
    this.failedAttempts = 0,
    this.cooldownUntil,
    this.errorMessage,
  });

  static const maxFailedAttempts = 5;
  static const cooldownDuration = Duration(seconds: 30);

  final int failedAttempts;
  final DateTime? cooldownUntil;
  final String? errorMessage;

  bool get isInCooldown {
    final until = cooldownUntil;
    if (until == null) return false;
    return DateTime.now().isBefore(until);
  }

  Duration? get cooldownRemaining {
    final until = cooldownUntil;
    if (until == null) return null;
    final remaining = until.difference(DateTime.now());
    if (remaining.isNegative) return null;
    return remaining;
  }

  AppLockState copyWith({
    int? failedAttempts,
    DateTime? cooldownUntil,
    bool clearCooldown = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AppLockState(
      failedAttempts: failedAttempts ?? this.failedAttempts,
      cooldownUntil: clearCooldown ? null : (cooldownUntil ?? this.cooldownUntil),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
