import 'dart:async';

import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:billing_baba/features/app_lock/data/app_lock_repository.dart';
import 'package:billing_baba/features/app_lock/presentation/widgets/app_lock_pin_pad.dart';
import 'package:billing_baba/features/app_lock/presentation/widgets/app_passcode_reset_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum PasscodeCheckResult {
  cancelled,

  /// The correct passcode was entered.
  verified,

  /// Forgotten passcode: verified by OTP and a new passcode was saved.
  changed,

  /// Forgotten passcode: verified by OTP and the passcode was turned off.
  turnedOff,
}

/// Asks for this device's passcode, with an OTP reset for a forgotten one.
///
/// [repository] asks for another company's passcode. The reset is not offered
/// then, as it works on the open company only.
Future<PasscodeCheckResult> showAppLockVerifyDialog(
  BuildContext context, {
  String title = 'Enter passcode',
  String subtitle = 'Required to edit or delete this transaction.',
  AppLockRepository? repository,
}) async {
  final isMobile = AppPlatform.current.isMobile;
  final body = _PasscodeCheck(
    title: title,
    subtitle: subtitle,
    isSheet: isMobile,
    repository: repository,
  );

  final result = isMobile
      ? await showModalBottomSheet<PasscodeCheckResult>(
          context: context,
          isScrollControlled: true,
          builder: (_) => body,
        )
      : await showDialog<PasscodeCheckResult>(
          context: context,
          barrierDismissible: false,
          builder: (_) => body,
        );
  return result ?? PasscodeCheckResult.cancelled;
}

class _PasscodeCheck extends ConsumerStatefulWidget {
  const _PasscodeCheck({
    required this.title,
    required this.subtitle,
    required this.isSheet,
    this.repository,
  });

  final String title;
  final String subtitle;
  final bool isSheet;
  final AppLockRepository? repository;

  @override
  ConsumerState<_PasscodeCheck> createState() => _PasscodeCheckState();
}

class _PasscodeCheckState extends ConsumerState<_PasscodeCheck> {
  final _controller = TextEditingController();
  String _sheetPin = '';
  var _submitting = false;
  var _resetting = false;
  var _wasInCooldown = false;
  Timer? _cooldownTicker;

  @override
  void initState() {
    super.initState();
    // Do not show an error left over from an earlier prompt.
    final lock = ref.read(appLockProvider.notifier);
    Future.microtask(lock.clearError);
    _cooldownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final inCooldown = ref.read(appLockProvider).isInCooldown;
      if (inCooldown || _wasInCooldown) {
        setState(() {});
      }
      _wasInCooldown = inCooldown;
    });
  }

  @override
  void dispose() {
    _cooldownTicker?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _finish(PasscodeCheckResult result) {
    Navigator.of(context).pop(result);
  }

  Future<void> _submit(String pin) async {
    if (_submitting || pin.length != 4) return;
    if (ref.read(appLockProvider).isInCooldown) return;

    setState(() => _submitting = true);
    final ok = await ref
        .read(appLockProvider.notifier)
        .submitPin(pin, repository: widget.repository);
    if (!mounted) return;
    if (ok) {
      _finish(PasscodeCheckResult.verified);
      return;
    }
    _controller.clear();
    setState(() {
      _sheetPin = '';
      _submitting = false;
    });
  }

  void _onDigit(int digit) {
    if (_sheetPin.length >= 4 || _submitting) return;
    setState(() => _sheetPin += '$digit');
    if (_sheetPin.length == 4) {
      unawaited(_submit(_sheetPin));
    }
  }

  void _onBackspace() {
    if (_sheetPin.isEmpty) return;
    setState(() => _sheetPin = _sheetPin.substring(0, _sheetPin.length - 1));
    ref.read(appLockProvider.notifier).clearError();
  }

  void _setResetting(bool value) {
    ref.read(appLockProvider.notifier).clearError();
    _controller.clear();
    setState(() {
      _sheetPin = '';
      _resetting = value;
    });
  }

  Widget _resetFlow() {
    return AppPasscodeResetFlow(
      onCancel: () => _setResetting(false),
      onPinChanged: () => _finish(PasscodeCheckResult.changed),
      onTurnedOff: () => _finish(PasscodeCheckResult.turnedOff),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appLockProvider);
    return widget.isSheet ? _buildSheet(context) : _buildDialog(context);
  }

  Widget _buildDialog(BuildContext context) {
    final message = ref.read(appLockProvider.notifier).blockingMessage;
    final inCooldown = ref.read(appLockProvider).isInCooldown;
    final canSubmit = !inCooldown && !_submitting;

    return AlertDialog(
      title: Text(_resetting ? 'Reset passcode' : widget.title),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(
          child: _resetting
              ? _resetFlow()
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _subtitle(),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: _controller,
                      autofocus: true,
                      enabled: canSubmit,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      maxLength: 4,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      decoration: InputDecoration(
                        labelText: 'Passcode',
                        errorText: message,
                        counterText: '',
                      ),
                      onSubmitted: (value) => unawaited(_submit(value)),
                    ),
                    if (widget.repository == null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: _submitting
                              ? null
                              : () => _setResetting(true),
                          child: const Text('Forgot PIN?'),
                        ),
                      ),
                  ],
                ),
        ),
      ),
      actions: _resetting
          ? null
          : [
              TextButton(
                onPressed: _submitting
                    ? null
                    : () => _finish(PasscodeCheckResult.cancelled),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: canSubmit
                    ? () => unawaited(_submit(_controller.text))
                    : null,
                child: const Text('Continue'),
              ),
            ],
    );
  }

  Widget _buildSheet(BuildContext context) {
    final message = ref.read(appLockProvider.notifier).blockingMessage;
    final inCooldown = ref.read(appLockProvider).isInCooldown;
    final bottomInset =
        MediaQuery.viewInsetsOf(context).bottom +
        MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _resetting ? 'Reset passcode' : widget.title,
              textAlign: TextAlign.center,
              style: AppTypography.inter(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            if (_resetting)
              _resetFlow()
            else ...[
              _subtitle(),
              const SizedBox(height: AppSpacing.lg),
              _PinDots(count: _sheetPin.length),
              if (message != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.error, fontSize: 12),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              AppLockPinPad(
                onDigit: _onDigit,
                onBackspace: _onBackspace,
                enabled: !inCooldown && !_submitting,
              ),
              const SizedBox(height: AppSpacing.md),
              if (widget.repository == null)
                TextButton(
                  onPressed: _submitting ? null : () => _setResetting(true),
                  child: const Text('Forgot PIN?'),
                ),
              TextButton(
                onPressed: () => _finish(PasscodeCheckResult.cancelled),
                child: const Text('Cancel'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _subtitle() {
    return Text(
      widget.subtitle,
      textAlign: widget.isSheet ? TextAlign.center : TextAlign.start,
      style: AppTypography.inter(
        fontSize: AppTypography.bodySmallSize,
        color: AppColors.textSecondary,
      ),
    );
  }
}

class _PinDots extends StatelessWidget {
  const _PinDots({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 4; i++)
          Container(
            width: 12,
            height: 12,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < count ? AppColors.primary : AppColors.divider,
            ),
          ),
      ],
    );
  }
}
