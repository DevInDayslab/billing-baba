import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';
import 'package:billing_baba/features/licensing/presentation/subscription_required_copy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SubscriptionRequiredCopy', () {
    test('new user without a plan', () {
      final copy = SubscriptionRequiredCopy.fromEntitlements(
        AccountEntitlements.unlicensed,
      );
      expect(copy.title, 'Subscribe to unlock full access');
      expect(copy.primaryActionLabel, 'View plans & subscribe');
      expect(copy.body, contains('preview mode'));
    });

    test('expired plan with expiry date', () {
      final copy = SubscriptionRequiredCopy.fromEntitlements(
        const AccountEntitlements(
          licensed: false,
          plan: 'pro',
          planName: 'Pro Annual',
          status: 'expired',
          expiresAt: '2020-01-15T00:00:00.000Z',
          gstCompanyLimit: 2,
          gstCompanyCount: 0,
          maxGstCompaniesReached: false,
        ),
      );
      expect(copy.title, 'Subscription expired');
      expect(copy.primaryActionLabel, 'Renew subscription');
      expect(copy.body, contains('Pro Annual'));
      expect(copy.body, contains('15 January 2020'));
    });
  });
}
