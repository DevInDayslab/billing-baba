/// Upper bound for item quantity fields (Indian UI: 99,99,99,999).
abstract final class ItemQuantityLimits {
  static const int maxWholeDigits = 9;

  static const int maxWholeUnits = 999999999;

  static const double maxQuantity = maxWholeUnits + 0.9999;

  static const String maxQuantityIndianLabel = '99,99,99,999';

  static double clamp(double value, {int decimalPlaces = 4}) {
    if (value <= 0) return 0;
    if (value > maxQuantity) return maxWholeUnits.toDouble();
    return value;
  }
}
