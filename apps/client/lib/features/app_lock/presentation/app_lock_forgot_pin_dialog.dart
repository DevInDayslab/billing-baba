import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_settings_actions.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/auth/services/otp_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showAppLockForgotPinDialog(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => _AppLockForgotPinDialog(
      parentRef: ref,
    ),
  );
}

class _AppLockForgotPinDialog extends ConsumerStatefulWidget {
  const _AppLockForgotPinDialog({required this.parentRef});

  final WidgetRef parentRef;

  @override
  ConsumerState<_AppLockForgotPinDialog> createState() =>
      _AppLockForgotPinDialogState();
}

class _AppLockForgotPinDialogState
    extends ConsumerState<_AppLockForgotPinDialog> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _otpService = OtpService();

  var _awaitingOtp = false;
  var _busy = false;
  String? _error;
  String? _reqId;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    setState(() {
      _error = null;
      _busy = true;
    });

    try {
      final auth = ref.read(authProvider);
      final session = auth.session;
      final phone = auth.phone;
      if (session == null || phone.isEmpty) {
        setState(() => _error = 'Sign in is unavailable. Try again later.');
        return;
      }

      final businessService =
          await ref.read(businessServiceProvider.future);
      final profile = await businessService.readCachedProfile();
      final profileEmail = profile?.email?.trim().toLowerCase();
      final enteredEmail = _emailController.text.trim().toLowerCase();
      if (profileEmail != null && profileEmail.isNotEmpty) {
        if (enteredEmail != profileEmail) {
          setState(() => _error = 'Email does not match this account.');
          return;
        }
      } else if (enteredEmail.isEmpty) {
        setState(() => _error = 'Enter the email on your account.');
        return;
      }

      final password = _passwordController.text.trim();
      if (!_awaitingOtp) {
        if (password.isEmpty) {
          setState(() => _error = 'Enter your account password.');
          return;
        }

        if (!_otpService.isSdkSupported) {
          setState(
            () => _error = 'Account sign-in is not supported on this device.',
          );
          return;
        }

        _reqId = await _otpService.sendOtp(phone);
        _awaitingOtp = true;
        _passwordController.clear();
        setState(() {
          _error = null;
        });
        return;
      }

      if (!RegExp(r'^\d{4,6}$').hasMatch(password)) {
        setState(() => _error = 'Enter the verification code from your phone.');
        return;
      }

      final reqId = _reqId;
      if (reqId == null || reqId.isEmpty) {
        setState(() => _error = 'Session expired. Try again.');
        _awaitingOtp = false;
        return;
      }

      final token = await _otpService.verifyOtp(reqId: reqId, otp: password);
      final authService = await ref.read(authServiceProvider.future);
      final loginSession = await authService.loginWithMsg91Token(
        msg91AccessToken: token,
        phone: phone,
      );

      if (loginSession.user.id != session.user.id) {
        setState(() => _error = 'Account verification failed.');
        return;
      }

      widget.parentRef.read(appLockProvider.notifier).resetAttemptCounter();
      await widget.parentRef
          .read(appLockProvider.notifier)
          .completeForgotPinReset();

      if (!mounted) return;
      Navigator.of(context).pop();
      await AppLockSettingsActions.completeDeviceSetup(
        context,
        widget.parentRef,
      );
    } on OtpException catch (e) {
      setState(() => _error = e.message);
    } on Object {
      setState(() => _error = 'Sign-in failed. Check your connection and retry.');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final passwordLabel = _awaitingOtp
        ? 'Verification code'
        : 'Password';

    return AlertDialog(
      title: const Text('Sign in to reset passcode'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _awaitingOtp
                  ? 'Enter the verification code sent to your phone.'
                  : 'Confirm your account with email and password. '
                      'We will send a verification code to your phone.',
              style: AppTypography.inter(
                fontSize: AppTypography.bodySmallSize,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _emailController,
              enabled: !_awaitingOtp && !_busy,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _passwordController,
              enabled: !_busy,
              obscureText: !_awaitingOtp,
              keyboardType: _awaitingOtp
                  ? TextInputType.number
                  : TextInputType.visiblePassword,
              inputFormatters: _awaitingOtp
                  ? [FilteringTextInputFormatter.digitsOnly]
                  : null,
              decoration: InputDecoration(
                labelText: passwordLabel,
                errorText: _error,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _signIn,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(_awaitingOtp ? 'Verify' : 'Sign in'),
        ),
      ],
    );
  }
}
