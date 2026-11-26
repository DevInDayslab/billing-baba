import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_providers.dart';
import 'package:billing_baba/features/app_lock/application/passcode_reset_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Forgot-passcode steps, shown inline.
///
/// It opens no dialogs or routes, so it also works on the lock screen, which
/// sits above the app navigator.
class AppPasscodeResetFlow extends ConsumerStatefulWidget {
  const AppPasscodeResetFlow({
    required this.onCancel,
    this.onPinChanged,
    this.onTurnedOff,
    super.key,
  });

  final VoidCallback onCancel;
  final VoidCallback? onPinChanged;
  final VoidCallback? onTurnedOff;

  @override
  ConsumerState<AppPasscodeResetFlow> createState() =>
      _AppPasscodeResetFlowState();
}

class _AppPasscodeResetFlowState extends ConsumerState<AppPasscodeResetFlow> {
  final _otpController = TextEditingController();
  final _pinController = TextEditingController();
  final _confirmController = TextEditingController();
  Timer? _resendTicker;

  @override
  void initState() {
    super.initState();
    // Keeps the "Resend OTP" countdown moving.
    _resendTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (ref.read(passcodeResetProvider).step == PasscodeResetStep.otp) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _resendTicker?.cancel();
    _otpController.dispose();
    _pinController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  PasscodeResetController get _controller =>
      ref.read(passcodeResetProvider.notifier);

  Future<void> _resend() async {
    _otpController.clear();
    await _controller.resendOtp();
  }

  Future<void> _saveNewPin() async {
    final saved = await _controller.saveNewPin(
      _pinController.text,
      _confirmController.text,
    );
    if (saved && mounted) widget.onPinChanged?.call();
  }

  Future<void> _turnOff() async {
    final done = await _controller.turnOff();
    if (done && mounted) widget.onTurnedOff?.call();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(passcodeResetProvider);
    final busy = state.isBusy;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...switch (state.step) {
          PasscodeResetStep.send => _sendStep(busy),
          PasscodeResetStep.otp => _otpStep(state),
          PasscodeResetStep.choose => _chooseStep(busy),
          PasscodeResetStep.newPin => _newPinStep(busy),
        },
        if (state.error != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            state.error!,
            textAlign: TextAlign.center,
            style: AppTypography.inter(
              fontSize: AppTypography.bodySmallSize,
              color: AppColors.error,
            ),
          ),
        ],
        if (busy) ...[
          const SizedBox(height: AppSpacing.md),
          const LinearProgressIndicator(minHeight: 2),
        ],
        const SizedBox(height: AppSpacing.sm),
        TextButton(
          onPressed: busy ? null : widget.onCancel,
          child: const Text('Cancel'),
        ),
      ],
    );
  }

  List<Widget> _sendStep(bool busy) {
    final phone = ref.watch(appPasscodeAccountPhoneProvider);
    return [
      _message(
        'We will send an OTP to your registered mobile number'
        '${_phoneEnding(phone)}.',
      ),
      const SizedBox(height: AppSpacing.lg),
      FilledButton(
        onPressed: busy ? null : () => unawaited(_controller.sendOtp()),
        child: const Text('Send OTP'),
      ),
    ];
  }

  List<Widget> _otpStep(PasscodeResetState state) {
    final phone = ref.watch(appPasscodeAccountPhoneProvider);
    final secondsLeft = state.resendSecondsLeft;
    void verify() =>
        unawaited(_controller.verifyOtp(_otpController.text));

    return [
      _message('Enter the OTP sent to your mobile${_phoneEnding(phone)}.'),
      const SizedBox(height: AppSpacing.md),
      TextField(
        key: const ValueKey('passcode-reset-otp'),
        controller: _otpController,
        autofocus: true,
        enabled: !state.isBusy,
        keyboardType: TextInputType.number,
        maxLength: passcodeResetOtpLength,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(labelText: 'OTP', counterText: ''),
        onSubmitted: (_) => verify(),
      ),
      const SizedBox(height: AppSpacing.md),
      FilledButton(
        onPressed: state.isBusy ? null : verify,
        child: const Text('Verify OTP'),
      ),
      TextButton(
        onPressed: state.isBusy || secondsLeft > 0
            ? null
            : () => unawaited(_resend()),
        child: Text(
          secondsLeft > 0 ? 'Resend OTP in ${secondsLeft}s' : 'Resend OTP',
        ),
      ),
    ];
  }

  List<Widget> _chooseStep(bool busy) {
    return [
      _message(
        'Mobile number verified. Set a new passcode, or turn the passcode off '
        'on this device (app lock and edit/delete protection).',
      ),
      const SizedBox(height: AppSpacing.lg),
      FilledButton(
        onPressed: busy ? null : _controller.chooseNewPin,
        child: const Text('Set new passcode'),
      ),
      const SizedBox(height: AppSpacing.sm),
      OutlinedButton(
        onPressed: busy ? null : () => unawaited(_turnOff()),
        child: const Text('Turn off passcode'),
      ),
    ];
  }

  List<Widget> _newPinStep(bool busy) {
    return [
      _message('Choose a new 4-digit passcode for this device.'),
      const SizedBox(height: AppSpacing.md),
      _pinField(
        key: const ValueKey('passcode-reset-new-pin'),
        controller: _pinController,
        label: 'New passcode',
        enabled: !busy,
        autofocus: true,
      ),
      const SizedBox(height: AppSpacing.sm),
      _pinField(
        key: const ValueKey('passcode-reset-confirm-pin'),
        controller: _confirmController,
        label: 'Confirm passcode',
        enabled: !busy,
        onSubmitted: () => unawaited(_saveNewPin()),
      ),
      const SizedBox(height: AppSpacing.md),
      FilledButton(
        onPressed: busy ? null : () => unawaited(_saveNewPin()),
        child: const Text('Save passcode'),
      ),
      TextButton(
        onPressed: busy ? null : _controller.backToChoice,
        child: const Text('Back'),
      ),
    ];
  }

  Widget _pinField({
    required Key key,
    required TextEditingController controller,
    required String label,
    required bool enabled,
    bool autofocus = false,
    VoidCallback? onSubmitted,
  }) {
    return TextField(
      key: key,
      controller: controller,
      autofocus: autofocus,
      enabled: enabled,
      obscureText: true,
      keyboardType: TextInputType.number,
      textInputAction: onSubmitted == null
          ? TextInputAction.next
          : TextInputAction.done,
      maxLength: 4,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(labelText: label, counterText: ''),
      onSubmitted: onSubmitted == null ? null : (_) => onSubmitted(),
    );
  }

  Widget _message(String text) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: AppTypography.inter(
        fontSize: AppTypography.bodySmallSize,
        color: AppColors.textSecondary,
      ),
    );
  }

  static String _phoneEnding(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 4) return '';
    return ' ending in ${digits.substring(digits.length - 4)}';
  }
}
