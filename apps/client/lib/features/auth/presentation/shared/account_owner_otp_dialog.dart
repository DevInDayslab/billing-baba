import 'dart:async';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/auth/data/account_deletion_repository.dart';
import 'package:billing_baba/features/auth/services/otp_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _otpLength = 6;
const _resendCooldown = Duration(seconds: 30);

/// Asks for an OTP sent to the account's registered mobile number and returns
/// the proof the server needs, or null when the user cancels.
///
/// Used before scheduling or cancelling account deletion.
Future<AccountOwnerVerification?> showAccountOwnerOtpDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  bool destructive = false,
}) {
  return showDialog<AccountOwnerVerification>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _AccountOwnerOtpDialog(
      title: title,
      confirmLabel: confirmLabel,
      destructive: destructive,
    ),
  );
}

class _AccountOwnerOtpDialog extends ConsumerStatefulWidget {
  const _AccountOwnerOtpDialog({
    required this.title,
    required this.confirmLabel,
    required this.destructive,
  });

  final String title;
  final String confirmLabel;
  final bool destructive;

  @override
  ConsumerState<_AccountOwnerOtpDialog> createState() =>
      _AccountOwnerOtpDialogState();
}

class _AccountOwnerOtpDialogState
    extends ConsumerState<_AccountOwnerOtpDialog> {
  final _otp = OtpService();
  final _codeController = TextEditingController();

  String _phone = '';
  String _reqId = '';
  bool _sent = false;
  bool _isReviewPhone = false;
  bool _busy = false;
  String? _error;
  DateTime? _resendAt;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _resendAt != null) setState(() {});
    });
    unawaited(_loadPhone());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _loadPhone() async {
    var phone = ref.read(authProvider).session?.user.phone ?? '';
    if (phone.isEmpty) {
      final storage = await ref.read(storageServiceProvider.future);
      phone = storage.read(StorageKeys.accountPhone) ?? '';
    }
    if (mounted) setState(() => _phone = phone);
  }

  int get _resendSecondsLeft {
    final at = _resendAt;
    if (at == null) return 0;
    final millis = at.difference(DateTime.now()).inMilliseconds;
    return millis > 0 ? (millis / 1000).ceil() : 0;
  }

  String get _phoneEnding {
    final digits = _phone.replaceAll(RegExp(r'\D'), '');
    return digits.length >= 4
        ? ' ending in ${digits.substring(digits.length - 4)}'
        : '';
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on OtpException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Object {
      if (mounted) {
        setState(
          () => _error =
              'Something went wrong. Check your connection and '
              'try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() => _run(() async {
    if (_phone.isEmpty) {
      throw const OtpException('No mobile number found for this account.');
    }
    // The App Review number cannot receive SMS; its fixed OTP is checked by
    // the server instead.
    final auth = await ref.read(authServiceProvider.future);
    if (!_otp.isMockMode && await auth.isReviewPhone(_phone)) {
      _isReviewPhone = true;
    } else {
      _reqId = await _otp.sendOtp(_phone);
    }
    if (!mounted) return;
    setState(() {
      _sent = true;
      _resendAt = DateTime.now().add(_resendCooldown);
    });
  });

  Future<void> _resend() => _run(() async {
    if (_isReviewPhone) return;
    try {
      _reqId = await _otp.retryOtp(_reqId);
    } on OtpException catch (e) {
      // An expired or used request cannot be retried — start a new one.
      if (!e.isConsumed) rethrow;
      _reqId = await _otp.sendOtp(_phone);
    }
    if (mounted) {
      setState(() => _resendAt = DateTime.now().add(_resendCooldown));
    }
  });

  Future<void> _verify() async {
    final code = _codeController.text.trim();
    if (code.length != _otpLength) {
      setState(() => _error = 'Enter the $_otpLength-digit OTP.');
      return;
    }
    if (_isReviewPhone) {
      Navigator.of(context).pop(AccountOwnerVerification.review(code));
      return;
    }
    await _run(() async {
      final token = await _otp.verifyOtp(reqId: _reqId, otp: code);
      if (mounted) {
        Navigator.of(context).pop(AccountOwnerVerification.otp(token));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final secondsLeft = _resendSecondsLeft;
    final actionStyle = widget.destructive
        ? FilledButton.styleFrom(backgroundColor: AppColors.error)
        : null;

    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _sent
                  ? 'Enter the OTP sent to your registered mobile number'
                        '$_phoneEnding.'
                  : 'To confirm it is you, we will send an OTP to your '
                        'registered mobile number$_phoneEnding.',
            ),
            if (_sent) ...[
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _codeController,
                autofocus: true,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                maxLength: _otpLength,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'OTP',
                  counterText: '',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) => unawaited(_verify()),
              ),
              if (!_isReviewPhone)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _busy || secondsLeft > 0
                        ? null
                        : () => unawaited(_resend()),
                    child: Text(
                      secondsLeft > 0
                          ? 'Resend OTP in ${secondsLeft}s'
                          : 'Resend OTP',
                    ),
                  ),
                ),
            ],
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(_error!, style: const TextStyle(color: AppColors.error)),
            ],
            if (_busy) ...[
              const SizedBox(height: AppSpacing.md),
              const LinearProgressIndicator(minHeight: 2),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: actionStyle,
          onPressed: _busy || _phone.isEmpty
              ? null
              : () => unawaited(_sent ? _verify() : _send()),
          child: Text(_sent ? widget.confirmLabel : 'Send OTP'),
        ),
      ],
    );
  }
}
