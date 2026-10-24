import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

const _fieldBorderColor = Color(0xFFE0E0E0);

/// Outline field whose label floats to the border on focus (Vyapar-style).
InputDecoration additionalItemFieldLabelDecoration(String label) {
  final labelStyle = AppTypography.inter(
    fontSize: AppTypography.bodySmallSize,
    color: AppColors.textSecondary,
  );
  return InputDecoration(
    labelText: label,
    floatingLabelBehavior: FloatingLabelBehavior.auto,
    alignLabelWithHint: false,
    isDense: true,
    labelStyle: labelStyle,
    floatingLabelStyle: labelStyle.copyWith(
      fontSize: AppTypography.captionSize,
      color: AppColors.textSecondary,
    ),
    contentPadding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.sm,
      vertical: 12,
    ),
    border: OutlineInputBorder(
      borderRadius: AppRadius.smBorder,
      borderSide: const BorderSide(color: _fieldBorderColor),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: AppRadius.smBorder,
      borderSide: const BorderSide(color: _fieldBorderColor),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: AppRadius.smBorder,
      borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
    ),
    disabledBorder: OutlineInputBorder(
      borderRadius: AppRadius.smBorder,
      borderSide: BorderSide(color: _fieldBorderColor.withValues(alpha: 0.6)),
    ),
  );
}
