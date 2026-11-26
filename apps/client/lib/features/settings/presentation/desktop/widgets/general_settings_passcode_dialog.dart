import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/app_lock/presentation/widgets/app_lock_pin_boxes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<String?> showGeneralPasscodeSetupDialog(BuildContext context) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (context) => const _GeneralPasscodeSetupDialog(),
  );
}

Future<String?> showGeneralPasscodeVerifyDialog(
  BuildContext context, {
  required String title,
  required String message,
}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _GeneralPasscodeSetupDialog(
      title: title,
      message: message,
      confirmLabel: 'Continue',
    ),
  );
}

class _GeneralPasscodeSetupDialog extends StatefulWidget {
  const _GeneralPasscodeSetupDialog({
    this.title = 'Set app passcode',
    this.message = 'Choose a 4-digit passcode to protect app access.',
    this.confirmLabel = 'Save',
  });

  final String title;
  final String message;
  final String confirmLabel;

  @override
  State<_GeneralPasscodeSetupDialog> createState() =>
      _GeneralPasscodeSetupDialogState();
}

class _GeneralPasscodeSetupDialogState extends State<_GeneralPasscodeSetupDialog> {
  final _controller = TextEditingController();
  String? _error;
  var _shakeCount = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
  }

  void _onChanged() => setState(() {
    if (_controller.text.isNotEmpty) _error = null;
  });

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _isComplete => _controller.text.length == kAppLockPinLength;

  void _submit() {
    final value = _controller.text.trim();
    if (!RegExp(r'^\d{4}$').hasMatch(value)) {
      HapticFeedback.mediumImpact();
      setState(() {
        _error = 'Enter a 4-digit passcode';
        _shakeCount++;
      });
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.xl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.primary.withValues(alpha: 0.1),
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    transitionBuilder: (child, animation) =>
                        ScaleTransition(scale: animation, child: child),
                    child: Icon(
                      _isComplete
                          ? Icons.lock_rounded
                          : Icons.lock_open_rounded,
                      key: ValueKey(_isComplete),
                      size: 28,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                widget.title,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                widget.message,
                textAlign: TextAlign.center,
                style: AppTypography.inter(
                  fontSize: AppTypography.bodySmallSize,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppLockPinField(
                controller: _controller,
                hasError: _error != null,
                shakeCount: _shakeCount,
                onSubmitted: _submit,
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                child: _error == null
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.sm),
                        child: Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: AppTypography.inter(
                            fontSize: AppTypography.bodySmallSize,
                            color: AppColors.error,
                          ),
                        ),
                      ),
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: _isComplete ? _submit : null,
                child: Text(widget.confirmLabel),
              ),
              const SizedBox(height: AppSpacing.xs),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
