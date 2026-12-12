import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

const bulkUpdateBorder = Color(0xFFE7E9F0);
const bulkUpdateHeaderBg = Color(0xFFF9FAFB);
const bulkUpdateFieldFill = Color(0xFFFCFCFD);
const bulkUpdateSelectedRow = Color(0xFFF4F0FF);
const bulkUpdateRowStripe = Color(0xFFFAFAFC);

TextStyle get bulkUpdateHeaderLabelStyle => AppTypography.inter(
  fontSize: 11,
  fontWeight: FontWeight.w500,
  letterSpacing: 0.45,
  color: AppColors.textSecondary,
);

TextStyle get bulkUpdateFieldTextStyle => AppTypography.inter(
  fontSize: 13,
  fontWeight: FontWeight.w400,
  color: AppColors.textPrimary,
);

InputDecoration bulkUpdateInputDecoration({Widget? prefixWidget}) {
  return InputDecoration(
    isDense: true,
    filled: true,
    fillColor: bulkUpdateFieldFill,
    prefixIcon: prefixWidget == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(left: 8, right: 2),
            child: prefixWidget,
          ),
    prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: bulkUpdateBorder),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: AppColors.primary.withValues(alpha: 0.45)),
    ),
  );
}
