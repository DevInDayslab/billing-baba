import 'dart:async';

import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:billing_baba/features/app_lock/presentation/widgets/app_lock_pin_pad.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Returns `true` when the user enters the correct device PIN.
Future<bool> showAppLockVerifyDialog(
  BuildContext context,
  WidgetRef ref, {
  String title = 'Enter passcode',
  String subtitle = 'Required to edit or delete this transaction.',
}) {
  final isMobile = AppPlatform.current.isMobile;
  if (isMobile) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: true,
      builder: (context) => _AppLockVerifySheet(
        title: title,
        subtitle: subtitle,
      ),
    ).then((value) => value ?? false);
  }

  return showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (context) => _AppLockVerifyDialog(
      title: title,
      subtitle: subtitle,
    ),
  ).then((value) => value ?? false);
}

class _AppLockVerifyDialog extends ConsumerStatefulWidget {
  const _AppLockVerifyDialog({
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  ConsumerState<_AppLockVerifyDialog> createState() =>
      _AppLockVerifyDialogState();
}

class _AppLockVerifyDialogState extends ConsumerState<_AppLockVerifyDialog> {
  final _controller = TextEditingController();
  var _submitting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
  final lock = ref.read(appLockControllerProvider);
    if (lock.isInCooldown) return;

    final pin = _controller.text.trim();
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      ref.read(appLockControllerProvider.notifier).clearError();
      setState(() {});
      return;
    }

    setState(() => _submitting = true);
    final ok =
        await ref.read(appLockControllerProvider.notifier).submitPin(pin);
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appLockControllerProvider);
    final message = ref.read(appLockControllerProvider.notifier).blockingMessage;
    final inCooldown = ref.read(appLockControllerProvider).isInCooldown;

    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.subtitle,
            style: AppTypography.inter(
              fontSize: AppTypography.bodySmallSize,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _controller,
            autofocus: true,
            enabled: !inCooldown && !_submitting,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 4,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'Passcode',
              errorText: message,
              counterText: '',
            ),
            onSubmitted: (_) => unawaited(_submit()),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: inCooldown || _submitting ? null : () => unawaited(_submit()),
          child: const Text('Continue'),
        ),
      ],
    );
  }
}

class _AppLockVerifySheet extends ConsumerStatefulWidget {
  const _AppLockVerifySheet({
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  ConsumerState<_AppLockVerifySheet> createState() =>
      _AppLockVerifySheetState();
}

class _AppLockVerifySheetState extends ConsumerState<_AppLockVerifySheet> {
  final List<int> _digits = [];

  Future<void> _onPinComplete() async {
    if (_digits.length != 4) return;
    final pin = _digits.join();
    final ok =
        await ref.read(appLockControllerProvider.notifier).submitPin(pin);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _digits.clear());
    }
  }

  void _onDigit(int d) {
    if (ref.read(appLockControllerProvider).isInCooldown) return;
    if (_digits.length >= 4) return;
    setState(() => _digits.add(d));
    if (_digits.length == 4) {
      unawaited(_onPinComplete());
    }
  }

  void _onBackspace() {
    if (_digits.isEmpty) return;
    setState(() => _digits.removeLast());
    ref.read(appLockControllerProvider.notifier).clearError();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appLockControllerProvider);
    final message = ref.read(appLockControllerProvider.notifier).blockingMessage;
    final inCooldown = ref.read(appLockControllerProvider).isInCooldown;

    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        top: AppSpacing.lg,
        bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.title,
            style: AppTypography.inter(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            widget.subtitle,
            textAlign: TextAlign.center,
            style: AppTypography.inter(
              fontSize: AppTypography.bodySmallSize,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _PinDots(count: _digits.length),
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
            digits: _digits,
            onDigit: _onDigit,
            onBackspace: _onBackspace,
            enabled: !inCooldown,
          ),
          const SizedBox(height: AppSpacing.md),
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
        ],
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
              color: i < count
                  ? AppColors.primary
                  : AppColors.divider,
            ),
          ),
      ],
    );
  }
}
