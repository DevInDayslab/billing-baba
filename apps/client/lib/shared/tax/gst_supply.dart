/// GST place-of-supply rules shared by sale and purchase documents.
///
/// Supply within the business's own state carries CGST + SGST (half each);
/// supply to another state carries IGST for the full amount.
library;

/// Whether a supply to [placeOfSupply] is inter-state for a business
/// registered in [businessState]. Unknown states count as intra-state, which
/// matches the server's fallback in `resolveTaxType`.
bool isInterStateSupply({
  required String? businessState,
  required String? placeOfSupply,
}) {
  final business = _normalizeState(businessState);
  final supply = _normalizeState(placeOfSupply);
  if (business.isEmpty || supply.isEmpty) return false;
  return business != supply;
}

String _normalizeState(String? value) => (value ?? '')
    .toLowerCase()
    .replaceAll('&', ' and ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// GST amounts for one line, ready for a document line row.
class LineGstSplit {
  const LineGstSplit({
    required this.taxType,
    required this.cgst,
    required this.sgst,
    required this.igst,
  });

  /// API tax type: `cgst_sgst`, `igst` or `none`.
  final String taxType;
  final double cgst;
  final double sgst;
  final double igst;
}

LineGstSplit splitLineGst({
  required double lineTax,
  required double taxPercent,
  required bool interState,
}) {
  if (taxPercent <= 0) {
    return const LineGstSplit(taxType: 'none', cgst: 0, sgst: 0, igst: 0);
  }
  if (interState) {
    return LineGstSplit(taxType: 'igst', cgst: 0, sgst: 0, igst: lineTax);
  }
  return LineGstSplit(
    taxType: 'cgst_sgst',
    cgst: lineTax / 2,
    sgst: lineTax / 2,
    igst: 0,
  );
}
