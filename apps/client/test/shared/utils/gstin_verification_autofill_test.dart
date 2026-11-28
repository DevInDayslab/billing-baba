import 'package:billing_baba/features/parties/models/gstin_verification_response.dart';
import 'package:billing_baba/shared/utils/gstin_verification_autofill.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GstinVerificationAutofill', () {
    test('resolveIndianStateName matches verification label', () {
      expect(
        GstinVerificationAutofill.resolveIndianStateName(
          verificationState: 'Maharashtra',
          gstin: '27AAACH7409R1Z1',
        ),
        'Maharashtra',
      );
    });

    test('resolveIndianStateName falls back to GSTIN state code', () {
      expect(
        GstinVerificationAutofill.resolveIndianStateName(
          verificationState: '',
          gstin: '27AAACH7409R1Z1',
        ),
        'Maharashtra',
      );
    });

    test('mapNatureOfBusinessToTypes maps retail business', () {
      expect(
        GstinVerificationAutofill.mapNatureOfBusinessToTypes(
          const ['Retail Business'],
          const ['Retail', 'Wholesale', 'Manufacturing', 'Service', 'Other'],
        ),
        ['Retail'],
      );
    });

    test('extractPincode reads six digit pin from address', () {
      expect(
        GstinVerificationAutofill.extractPincode(
          'Shop 1, MG Road, Pune, Maharashtra 411001',
        ),
        '411001',
      );
    });

    test('mapTaxpayerTypeToGstType maps Regular and Composition', () {
      expect(
        GstinVerificationAutofill.mapTaxpayerTypeToGstType('Regular'),
        'Registered Business - Regular',
      );
      expect(
        GstinVerificationAutofill.mapTaxpayerTypeToGstType(' composition '),
        'Registered Business - Composition',
      );
      expect(
        GstinVerificationAutofill.mapTaxpayerTypeToGstType('Regular Taxpayer'),
        'Registered Business - Regular',
      );
    });

    test(
      'gstTypeForVerifiedDetails defaults to Regular when taxpayer type missing',
      () {
        const details = GstinDetails(
          gstin: '27AABCU9603R1ZN',
          legalName: 'Test Co',
          tradeName: '',
          status: 'Active',
          constitution: '',
          taxpayerType: '',
          registrationDate: '',
          state: 'Maharashtra',
          pan: '',
          address: '',
          natureOfBusiness: [],
        );
        expect(
          GstinVerificationAutofill.gstTypeForVerifiedDetails(details),
          'Registered Business - Regular',
        );
      },
    );
  });
}
