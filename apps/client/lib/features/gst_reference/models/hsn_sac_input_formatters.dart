import 'package:flutter/services.dart';

/// GST-aligned HSN/SAC code length limits (digits only).
abstract final class HsnSacInputFormatters {
  /// Maximum length for goods HSN (8-digit tariff line).
  static const int maxHsnLength = 8;

  /// Maximum length for services SAC.
  static const int maxSacLength = 6;

  static int maxLength({required bool isService}) =>
      isService ? maxSacLength : maxHsnLength;

  static List<TextInputFormatter> digitsOnly({required bool isService}) {
    return [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(maxLength(isService: isService)),
    ];
  }
}
