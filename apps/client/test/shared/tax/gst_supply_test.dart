import 'package:billing_baba/shared/tax/gst_supply.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('isInterStateSupply', () {
    test('same state is intra-state', () {
      expect(
        isInterStateSupply(
          businessState: 'Maharashtra',
          placeOfSupply: 'Maharashtra',
        ),
        isFalse,
      );
    });

    test('different state is inter-state', () {
      expect(
        isInterStateSupply(
          businessState: 'Maharashtra',
          placeOfSupply: 'Karnataka',
        ),
        isTrue,
      );
    });

    test('compares names ignoring case, spacing and & vs and', () {
      expect(
        isInterStateSupply(
          businessState: '  jammu &  kashmir ',
          placeOfSupply: 'Jammu and Kashmir',
        ),
        isFalse,
      );
    });

    test('unknown state on either side falls back to intra-state', () {
      expect(
        isInterStateSupply(businessState: null, placeOfSupply: 'Karnataka'),
        isFalse,
      );
      expect(
        isInterStateSupply(businessState: 'Maharashtra', placeOfSupply: ''),
        isFalse,
      );
    });
  });

  group('splitLineGst', () {
    test('intra-state splits tax equally into CGST and SGST', () {
      final split = splitLineGst(lineTax: 18, taxPercent: 18, interState: false);
      expect(split.taxType, 'cgst_sgst');
      expect(split.cgst, 9);
      expect(split.sgst, 9);
      expect(split.igst, 0);
    });

    test('inter-state puts the whole tax into IGST', () {
      final split = splitLineGst(lineTax: 18, taxPercent: 18, interState: true);
      expect(split.taxType, 'igst');
      expect(split.cgst, 0);
      expect(split.sgst, 0);
      expect(split.igst, 18);
    });

    test('zero rate is untaxed either way', () {
      final split = splitLineGst(lineTax: 0, taxPercent: 0, interState: true);
      expect(split.taxType, 'none');
      expect(split.igst, 0);
      expect(split.cgst, 0);
    });
  });
}
