import 'package:billing_baba/shared/utils/gstin_verification_autofill.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('a party\'s state is stored as its GST code', () {
    test('name to code', () {
      expect(GstinVerificationAutofill.stateCodeForName('Delhi'), '07');
      expect(GstinVerificationAutofill.stateCodeForName('maharashtra'), '27');
      expect(
        GstinVerificationAutofill.stateCodeForName('Andaman & Nicobar Islands'),
        '35',
      );
    });

    test('a partial or unknown name gives no code, not a wrong one', () {
      expect(GstinVerificationAutofill.stateCodeForName('Pradesh'), isNull);
      expect(GstinVerificationAutofill.stateCodeForName(''), isNull);
      expect(GstinVerificationAutofill.stateCodeForName(null), isNull);
    });

    test('code back to the name the app shows', () {
      expect(GstinVerificationAutofill.stateNameForCode('07'), 'Delhi');
      expect(GstinVerificationAutofill.stateNameForCode('7'), 'Delhi');
      expect(
        GstinVerificationAutofill.stateNameForCode('37'),
        'Andhra Pradesh',
      );
      expect(GstinVerificationAutofill.stateNameForCode('99'), isNull);
      expect(GstinVerificationAutofill.stateNameForCode(null), isNull);
    });

    test('every state round-trips', () {
      for (var code = 1; code <= 38; code++) {
        final c = code.toString().padLeft(2, '0');
        final name = GstinVerificationAutofill.stateNameForCode(c);
        if (name == null) continue;
        expect(GstinVerificationAutofill.stateCodeForName(name), c);
      }
    });
  });
}
