import 'package:billing_baba/features/gst_reference/models/hsn_sac_input_formatters.dart';
import 'package:billing_baba/features/gst_reference/presentation/hsn_sac_highlighted_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('max length follows GST goods vs services', () {
    expect(HsnSacInputFormatters.maxLength(isService: false), 8);
    expect(HsnSacInputFormatters.maxLength(isService: true), 6);
  });

  test('hsnSacHighlightRanges finds case-insensitive substring', () {
    final ranges = hsnSacHighlightRanges(
      'VACCINES FOR HUMAN MEDICINE',
      'medicine',
    );
    expect(ranges, hasLength(1));
    expect(
      'VACCINES FOR HUMAN MEDICINE'.substring(
        ranges.first.start,
        ranges.first.end,
      ),
      'MEDICINE',
    );
  });
}
