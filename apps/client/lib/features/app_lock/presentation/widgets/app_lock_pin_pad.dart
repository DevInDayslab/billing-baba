import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Mobile numeric keypad for 4-digit app lock PIN.
class AppLockPinPad extends StatelessWidget {
  const AppLockPinPad({
    required this.digits,
    required this.onDigit,
    required this.onBackspace,
    super.key,
    this.enabled = true,
  });

  final List<int> digits;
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
      childAspectRatio: 1.6,
      children: [
        for (var n = 1; n <= 9; n++) _DigitKey(label: '$n', onTap: () => onDigit(n), enabled: enabled),
        const SizedBox.shrink(),
        _DigitKey(label: '0', onTap: () => onDigit(0), enabled: enabled),
        _DigitKey(
          label: '⌫',
          onTap: onBackspace,
          enabled: enabled && digits.isNotEmpty,
        ),
      ],
    );
  }
}

class _DigitKey extends StatelessWidget {
  const _DigitKey({
    required this.label,
    required this.onTap,
    required this.enabled,
  });

  final String label;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: enabled ? AppColors.surface : AppColors.background,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Center(
          child: Text(
            label,
            style: AppTypography.inter(
              fontSize: 22,
              fontWeight: FontWeight.w500,
              color: enabled ? AppColors.textPrimary : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
