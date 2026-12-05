import 'package:billing_baba/shared/utils/indian_address_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('IndianAddressParser.parse', () {
    test('splits GST portal address with em dash pincode', () {
      final parsed = IndianAddressParser.parse(
        'B-1 / F-12, Mohan Co-Operative Industrial Estate, Main Mathura Road, '
        'Badarpur, South Delhi, Delhi — 110044',
      );
      expect(
        parsed.addressLine,
        'B-1 / F-12, Mohan Co-Operative Industrial Estate, '
        'Main Mathura Road, Badarpur',
      );
      expect(parsed.city, 'South Delhi');
      expect(parsed.state, 'Delhi');
      expect(parsed.pincode, '110044');
    });

    test('handles comma-separated pincode and trailing India', () {
      final parsed = IndianAddressParser.parse(
        'Shop 4, MG Road, Pune, Maharashtra, 411001, India',
      );
      expect(parsed.addressLine, 'Shop 4, MG Road');
      expect(parsed.city, 'Pune');
      expect(parsed.state, 'Maharashtra');
      expect(parsed.pincode, '411001');
    });

    test('keeps everything in address line when no structure is found', () {
      final parsed = IndianAddressParser.parse('Near old bus stand');
      expect(parsed.addressLine, 'Near old bus stand');
      expect(parsed.city, '');
      expect(parsed.state, isNull);
      expect(parsed.pincode, '');
    });

    test('does not treat house numbers as pincode', () {
      final parsed = IndianAddressParser.parse('Plot 12, Sector 5, Noida');
      expect(parsed.pincode, '');
      expect(parsed.city, 'Noida');
      expect(parsed.addressLine, 'Plot 12, Sector 5');
    });
  });
}
