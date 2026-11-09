import 'package:flutter/material.dart';

/// Figma-aligned tokens for the mobile Add Party screen.
abstract final class MobileAddPartyTheme {
  static const pageBackground = Color(0xFFF7F8FA);
  static final cardBorder = Color.fromRGBO(226, 232, 240, 0.9);

  static const horizontalPadding = 16.0;
  static const sectionSpacing = 12.0;
  static const fieldSpacing = 12.0;
  static const cardPadding = 14.0;
  static const cardRadius = 16.0;
  static const tabBarHeight = 44.0;
  static const profilePhotoSize = 76.0;

  /// Lines up right-column fields with the avatar (Photo label + gap).
  static const photoColumnHeaderInset = 17.0;

  // --- GSTIN verify (search) icon — mobile only; tune here ---
  /// Search / verify icon size inside the GSTIN field.
  static const double gstinVerifyIconSize = 20;

  /// Hit target for the icon (`suffixIconConstraints` on the GSTIN field).
  static const BoxConstraints gstinVerifyIconConstraints = BoxConstraints(
    minWidth: 40,
    minHeight: 40,
  );

  /// Extra inset on the icon’s trailing edge (negative nudges toward the border).
  static const double gstinVerifyTrailingInset = 2;

  static BoxDecoration sectionCardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(cardRadius),
      border: Border.all(color: cardBorder),
      boxShadow: const [
        BoxShadow(
          color: Color(0x05000000),
          blurRadius: 3,
          offset: Offset(0, 1),
        ),
        BoxShadow(
          color: Color(0x0A000000),
          blurRadius: 10,
          offset: Offset(0, 2),
        ),
      ],
    );
  }
}
