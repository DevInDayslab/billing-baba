import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Mobile numeric keypad for 4-digit app lock PIN.
class AppLockPinPad extends StatelessWidget {
  const AppLockPinPad({
    required this.onDigit,
    required this.onBackspace,
    super.key,
    this.enabled = true,
  });

  static const _digits = [1, 2, 3, 4, 5, 6, 7, 8, 9];

  final ValueChanged<int> onDigit;
  final VoidCallback onBackspace;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: AppSpacing.sm,
      crossAxisSpacing: AppSpacing.sm,
      childAspectRatio: 1.35,
      children: [
        for (final d in _digits)
          _KeyButton(
            label: '$d',
            enabled: enabled,
            onPressed: () {
              HapticFeedback.lightImpact();
              onDigit(d);
            },
          ),
        const SizedBox.shrink(),
        _KeyButton(
          label: '0',
          enabled: enabled,
          onPressed: () {
            HapticFeedback.lightImpact();
            onDigit(0);
          },
        ),
        _KeyButton(
          icon: Icons.backspace_outlined,
          enabled: enabled,
          onPressed: () {
            HapticFeedback.lightImpact();
            onBackspace();
          },
        ),
      ],
    );
  }
}

class _KeyButton extends StatelessWidget {
  const _KeyButton({
    this.label,
    this.icon,
    required this.onPressed,
    required this.enabled,
  });

  final String? label;
  final IconData? icon;
  final VoidCallback onPressed;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        onTap: enabled ? onPressed : null,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Center(
          child: icon != null
              ? Icon(icon, color: AppColors.textPrimary)
              : Text(
                  label ?? '',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
      ),
    );
  }
}
