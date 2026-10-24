String formatUnitConversionLabel({
  required String baseFullName,
  required String secondaryFullName,
  required double factor,
}) {
  final factorLabel = factor == factor.roundToDouble()
      ? factor.round().toString()
      : factor.toString();
  return '1 $baseFullName = $factorLabel $secondaryFullName';
}
