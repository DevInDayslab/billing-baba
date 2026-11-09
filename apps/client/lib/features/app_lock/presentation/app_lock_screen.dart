import 'dart:async';

import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_settings_actions.dart';
import 'package:billing_baba/features/app_lock/domain/app_lock_state.dart';
import 'package:billing_baba/features/app_lock/presentation/app_lock_forgot_pin_dialog.dart';
import 'package:billing_baba/features/app_lock/presentation/widgets/app_lock_pin_pad.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppLockScreen extends ConsumerStatefulWidget {
  const AppLockScreen({
    required this.mode,
    super.key,
  });

  final AppLockStatus mode;

  @override
  ConsumerState<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends ConsumerState<AppLockScreen> {
  final _desktopPinController = TextEditingController();
  String _mobilePin = '';
  Timer? _cooldownTicker;

  @override
  void initState() {
    super.initState();
    _cooldownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final lock = ref.read(appLockProvider);
      if (lock.isInCooldown || lock.cooldownSecondsRemaining != null) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _cooldownTicker?.cancel();
    _desktopPinController.dispose();
    super.dispose();
  }

  Future<void> _submitPin(String pin) async {
    if (pin.length != 4) return;
    final notifier = ref.read(appLockProvider.notifier);
  final ok = await notifier.tryUnlock(pin);
    if (!mounted) return;
    if (!ok) {
      _mobilePin = '';
      _desktopPinController.clear();
      setState(() {});
    }
  }

  void _onMobileDigit(int d) {
    final lock = ref.read(appLockProvider);
    if (!lock.enabledForInput) return;
    if (_mobilePin.length >= 4) return;
    setState(() => _mobilePin += '$d');
    if (_mobilePin.length == 4) {
      unawaited(_submitPin(_mobilePin));
    }
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(appLockProvider);
    final isMobile = !AppPlatform.current.isDesktop;
    final cooldown = lock.cooldownSecondsRemaining;

    return Actions(
      actions: {
        DoNothingAndStopPropagationIntent: DoNothingAction(),
      },
      child: Shortcuts(
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.escape):
              DoNothingAndStopPropagationIntent(),
        },
        child: PopScope(
          canPop: false,
          child: Material(
            color: AppColors.background,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.lock_outline_rounded,
                      size: 48,
                      color: AppColors.primary,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      widget.mode == AppLockStatus.needsSetup
                          ? 'Set passcode on this device'
                          : 'Enter passcode',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      widget.mode == AppLockStatus.needsSetup
                          ? 'Passcode is enabled for this business. Set a PIN on this device before continuing.'
                          : 'Enter your 4-digit passcode to unlock Billing Baba.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    if (widget.mode == AppLockStatus.needsSetup) ...[
                      FilledButton(
                        onPressed: () => AppLockSettingsActions
                            .completeDeviceSetup(context, ref),
                        child: const Text('Set passcode'),
                      ),
                    ] else if (isMobile) ...[
                      _PinDots(count: _mobilePin.length),
                      const SizedBox(height: AppSpacing.lg),
                    ] else
                      TextField(
                        controller: _desktopPinController,
                        obscureText: true,
                        enabled: lock.enabledForInput,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: InputDecoration(
                          labelText: 'Passcode',
                          errorText: lock.errorMessage,
                          counterText: '',
                        ),
                        onSubmitted: (_) =>
                            _submitPin(_desktopPinController.text),
                      ),
                    if (lock.errorMessage != null && isMobile) ...[
                      Text(
                        lock.errorMessage!,
                        style: const TextStyle(color: AppColors.error),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    if (cooldown != null) ...[
                      Text(
                        'Try again in ${cooldown}s',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    if (widget.mode != AppLockStatus.needsSetup && isMobile)
                      AppLockPinPad(
                        digits: const [1, 2, 3, 4, 5, 6, 7, 8, 9],
                        enabled: lock.enabledForInput,
                        onDigit: _onMobileDigit,
                        onBackspace: () {
                          if (_mobilePin.isEmpty) return;
                          setState(
                            () => _mobilePin = _mobilePin.substring(
                              0,
                              _mobilePin.length - 1,
                            ),
                          );
                        },
                      )
                    else if (widget.mode != AppLockStatus.needsSetup)
                      FilledButton(
                        onPressed: lock.enabledForInput
                            ? () => _submitPin(_desktopPinController.text)
                            : null,
                        child: lock.isProcessing
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('Unlock'),
                      ),
                    if (widget.mode == AppLockStatus.locked) ...[
                      const SizedBox(height: AppSpacing.lg),
                      TextButton(
                        onPressed: lock.isProcessing
                            ? null
                            : () => showAppLockForgotPinDialog(
                                context,
                                ref,
                              ),
                        child: const Text('Forgot PIN?'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  ),
    );
  }
}

class DoNothingAndStopPropagationIntent extends Intent {
  const DoNothingAndStopPropagationIntent();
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
            width: 14,
            height: 14,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < count ? AppColors.primary : Colors.transparent,
              border: Border.all(
                color: i < count ? AppColors.primary : AppColors.textSecondary,
                width: 1.5,
              ),
            ),
          ),
      ],
    );
  }
}

extension on AppLockState {
  bool get enabledForInput => !isInCooldown && !isProcessing;
}
