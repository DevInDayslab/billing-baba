import 'package:billing_baba/features/auth/models/auth_session.dart';
import 'package:billing_baba/features/auth/models/auth_user.dart';
import 'package:billing_baba/features/auth/models/business_summary.dart';
import 'package:billing_baba/features/collaboration/application/account_company_access.dart';
import 'package:flutter_test/flutter_test.dart';

AuthSession _session(List<BusinessSummary> businesses) {
  return AuthSession(
    accessToken: 'token',
    refreshToken: 'refresh',
    expiresIn: 900,
    user: const AuthUser(id: 'u1', phone: '919999999999'),
    businesses: businesses,
  );
}

void main() {
  group('AccountCompanyAccess', () {
    test('hasOwnedBusiness detects owner membership', () {
      final session = _session([
        const BusinessSummary(id: 'a', name: 'A', role: 'owner'),
        const BusinessSummary(id: 'b', name: 'B', role: 'staff'),
      ]);
      expect(AccountCompanyAccess.hasOwnedBusiness(session), isTrue);
    });

    test('showCompanySwitcher when owner or multiple memberships', () {
      expect(
        AccountCompanyAccess.showCompanySwitcher(
          _session([
            const BusinessSummary(id: 'a', name: 'A', role: 'staff'),
          ]),
        ),
        isFalse,
      );
      expect(
        AccountCompanyAccess.showCompanySwitcher(
          _session([
            const BusinessSummary(id: 'a', name: 'A', role: 'staff'),
            const BusinessSummary(id: 'b', name: 'B', role: 'staff'),
          ]),
        ),
        isTrue,
      );
      expect(
        AccountCompanyAccess.showCompanySwitcher(
          _session([
            const BusinessSummary(id: 'a', name: 'A', role: 'owner'),
          ]),
        ),
        isTrue,
      );
    });

    test(
      'shouldBlockBusinessListWhenAuthenticated for single shared member',
      () {
        final session = _session([
          const BusinessSummary(id: 'a', name: 'A', role: 'staff'),
        ]);
        expect(
          AccountCompanyAccess.shouldBlockBusinessListWhenAuthenticated(
            session: session,
            hasBusinessScope: true,
          ),
          isTrue,
        );
        expect(
          AccountCompanyAccess.shouldBlockBusinessListWhenAuthenticated(
            session: session,
            hasBusinessScope: false,
          ),
          isFalse,
        );
      },
    );

    test('canCreateBusiness rules', () {
      expect(
        AccountCompanyAccess.canCreateBusiness(
          session: _session([
            const BusinessSummary(id: 'a', name: 'A', role: 'owner'),
          ]),
          accountLicensed: true,
        ),
        isTrue,
      );
      expect(
        AccountCompanyAccess.canCreateBusiness(
          session: _session([
            const BusinessSummary(id: 'a', name: 'A', role: 'owner'),
          ]),
          accountLicensed: false,
        ),
        isFalse,
      );
      expect(
        AccountCompanyAccess.canCreateBusiness(
          session: _session([]),
          hasPendingInvites: false,
        ),
        isTrue,
      );
      expect(
        AccountCompanyAccess.canCreateBusiness(
          session: _session([]),
          hasPendingInvites: true,
        ),
        isFalse,
      );
      expect(
        AccountCompanyAccess.canCreateBusiness(
          session: _session([
            const BusinessSummary(id: 'a', name: 'A', role: 'staff'),
          ]),
        ),
        isFalse,
      );
    });
  });
}
