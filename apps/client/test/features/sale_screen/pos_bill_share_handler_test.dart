import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/sale_screen/application/pos_bill_share_handler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PosBillSharePhoneResolution', () {
    test('waMeDigitsForParty returns digits for valid 10-digit phone', () {
      const party = PartyModel(
        id: 'p1',
        name: 'Acme',
        phone: '9876543210',
      );
      expect(
        PosBillSharePhoneResolution.waMeDigitsForParty(party),
        '919876543210',
      );
    });

    test('waMeDigitsForParty returns null for invalid phone', () {
      const party = PartyModel(
        id: 'p1',
        name: 'Acme',
        phone: '123',
      );
      expect(PosBillSharePhoneResolution.waMeDigitsForParty(party), isNull);
    });

    test('waMeDigitsForParty returns null when party is null', () {
      expect(PosBillSharePhoneResolution.waMeDigitsForParty(null), isNull);
    });

    test('waMeDigitsForManualEntry normalizes valid input', () {
      expect(
        PosBillSharePhoneResolution.waMeDigitsForManualEntry('98765 43210'),
        '919876543210',
      );
    });

    test('waMeDigitsForManualEntry returns null for walk-in invalid input', () {
      expect(
        PosBillSharePhoneResolution.waMeDigitsForManualEntry('12'),
        isNull,
      );
    });
  });
}
