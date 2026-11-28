import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_providers.dart';
import 'package:billing_baba/features/app_lock/application/device_passcode_provider.dart';
import 'package:billing_baba/features/app_lock/data/app_passcode_crypto.dart';
import 'package:billing_baba/features/auth/services/otp_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const passcodeResetOtpLength = 6;
const passcodeResetResendCooldown = Duration(seconds: 30);

enum PasscodeResetStep {
  /// Ask to send the OTP.
  send,

  /// Waiting for the OTP.
  otp,

  /// Phone verified: change the passcode or turn it off.
  choose,

  /// Entering the new passcode.
  newPin,
}

class PasscodeResetState {
  const PasscodeResetState({
    this.step = PasscodeResetStep.send,
    this.isBusy = false,
    this.error,
    this.reqId = '',
    this.resendAvailableAt,
  });

  final PasscodeResetStep step;
  final bool isBusy;
  final String? error;
  final String reqId;
  final DateTime? resendAvailableAt;

  int get resendSecondsLeft {
    final availableAt = resendAvailableAt;
    if (availableAt == null) return 0;
    final millis = availableAt.difference(DateTime.now()).inMilliseconds;
    return millis > 0 ? (millis / 1000).ceil() : 0;
  }

  PasscodeResetState copyWith({
    PasscodeResetStep? step,
    bool? isBusy,
    String? error,
    bool clearError = false,
    String? reqId,
    DateTime? resendAvailableAt,
  }) {
    return PasscodeResetState(
      step: step ?? this.step,
      isBusy: isBusy ?? this.isBusy,
      error: clearError ? null : error ?? this.error,
      reqId: reqId ?? this.reqId,
      resendAvailableAt: resendAvailableAt ?? this.resendAvailableAt,
    );
  }
}

/// Forgot-passcode flow: OTP to the account's phone, then change or turn off.
///
/// Only proves ownership of the phone. It deliberately does not sign in again,
/// so the current session and selected company are left untouched.
class PasscodeResetController extends Notifier<PasscodeResetState> {
  @override
  PasscodeResetState build() => const PasscodeResetState();

  Future<void> sendOtp() async {
    final phone = ref.read(appPasscodeAccountPhoneProvider);
    if (phone.isEmpty) {
      state = state.copyWith(
        error: 'No phone number found for this account.',
      );
      return;
    }
    final otp = ref.read(appPasscodeOtpServiceProvider);
    await _run(() async {
      final reqId = await otp.sendOtp(phone);
      if (!ref.mounted) return;
      _onOtpSent(reqId);
    });
  }

  Future<void> resendOtp() async {
    if (state.resendSecondsLeft > 0) return;
    final phone = ref.read(appPasscodeAccountPhoneProvider);
    final otp = ref.read(appPasscodeOtpServiceProvider);
    final reqId = state.reqId;
    await _run(() async {
      String next;
      try {
        next = await otp.retryOtp(reqId);
      } on OtpException catch (e) {
        // An expired or used request cannot be retried — start a new one.
        if (!e.isConsumed) rethrow;
        next = await otp.sendOtp(phone);
      }
      if (!ref.mounted) return;
      _onOtpSent(next);
    });
  }

  Future<void> verifyOtp(String code) async {
    final trimmed = code.trim();
    if (trimmed.length != passcodeResetOtpLength) {
      state = state.copyWith(
        error: 'Enter the $passcodeResetOtpLength-digit OTP.',
      );
      return;
    }
    final otp = ref.read(appPasscodeOtpServiceProvider);
    final reqId = state.reqId;
    await _run(() async {
      await otp.verifyOtp(reqId: reqId, otp: trimmed);
      if (!ref.mounted) return;
      state = state.copyWith(step: PasscodeResetStep.choose);
    });
  }

  void chooseNewPin() {
    if (state.step != PasscodeResetStep.choose) return;
    state = state.copyWith(step: PasscodeResetStep.newPin, clearError: true);
  }

  void backToChoice() {
    if (state.step != PasscodeResetStep.newPin) return;
    state = state.copyWith(step: PasscodeResetStep.choose, clearError: true);
  }

  /// Saves the new passcode. Returns `true` on success.
  Future<bool> saveNewPin(String pin, String confirmation) async {
    if (state.step != PasscodeResetStep.newPin) return false;
    if (!AppPasscodeCrypto.isValidPin(pin)) {
      state = state.copyWith(error: 'Enter a 4-digit passcode.');
      return false;
    }
    if (pin != confirmation) {
      state = state.copyWith(error: 'Passcodes do not match.');
      return false;
    }

    final passcode = ref.read(devicePasscodeProvider.notifier);
    final lock = ref.read(appLockProvider.notifier);
    return _run(() async {
      final settings = await ref.read(devicePasscodeProvider.future);
      await passcode.savePin(pin);
      lock.resetAttemptCounter();
      // Proven owner of the account, so do not ask for the PIN straight away.
      if (settings.appLock) lock.markUnlocked();
    });
  }

  /// Turns the passcode off on this device. Returns `true` on success.
  Future<bool> turnOff() async {
    if (state.step != PasscodeResetStep.choose) return false;
    final passcode = ref.read(devicePasscodeProvider.notifier);
    final lock = ref.read(appLockProvider.notifier);
    return _run(() async {
      await passcode.turnOffAll();
      lock.resetAttemptCounter();
    });
  }

  void _onOtpSent(String reqId) {
    state = state.copyWith(
      step: PasscodeResetStep.otp,
      reqId: reqId,
      resendAvailableAt: DateTime.now().add(passcodeResetResendCooldown),
    );
  }

  Future<bool> _run(Future<void> Function() action) async {
    if (state.isBusy) return false;
    state = state.copyWith(isBusy: true, clearError: true);
    String? error;
    try {
      await action();
    } on OtpException catch (e) {
      error = e.message;
    } on Object {
      error = 'Something went wrong. Please try again.';
    }
    // The lock screen disposes this controller as soon as it unlocks.
    if (ref.mounted) {
      state = state.copyWith(isBusy: false, error: error);
    }
    return error == null;
  }
}

final passcodeResetProvider =
    NotifierProvider.autoDispose<PasscodeResetController, PasscodeResetState>(
      PasscodeResetController.new,
    );
