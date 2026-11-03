import 'package:billing_baba/features/auth/models/business_summary.dart';
import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';
import 'package:billing_baba/features/licensing/domain/gst_company_limit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const entitlementsAtLimit = AccountEntitlements(
    licensed: true,
    plan: 'pro',
    planName: 'Pro',
    status: 'active',
    gstCompanyLimit: 2,
    gstCompanyCount: 2,
    maxGstCompaniesReached: true,
  );

  group('GstCompanyLimit', () {
    test('counts owned businesses with GSTIN', () {
      final count = GstCompanyLimit.countOwnedGstCompanies([
        const BusinessSummary(
          id: '1',
          name: 'A',
          role: 'owner',
          gstin: '29ABCDE1234F1Z5',
        ),
        const BusinessSummary(id: '2', name: 'B', role: 'member', gstin: 'x'),
        const BusinessSummary(id: '3', name: 'C', role: 'owner'),
      ]);
      expect(count, 1);
    });

    test('blocks new GST when limit reached', () {
      expect(
        GstCompanyLimit.canAttachGstOnCreate(
          entitlements: entitlementsAtLimit,
          gstin: '29ABCDE1234F1Z5',
        ),
        isFalse,
      );
      expect(
        GstCompanyLimit.canAttachGstOnCreate(
          entitlements: entitlementsAtLimit,
          gstin: '',
        ),
        isTrue,
      );
    });

    test('allows editing GST on company that already has GSTIN', () {
      expect(
        GstCompanyLimit.canAttachGstOnProfileUpdate(
          entitlements: entitlementsAtLimit,
          existingGstin: '29ABCDE1234F1Z5',
          newGstin: '29ABCDE1234F1Z6',
        ),
        isTrue,
      );
    });
  });
}
