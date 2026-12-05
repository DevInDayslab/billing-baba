import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/collaboration/application/account_company_access.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_directory_provider.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_relationship.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final accountCompanyAccessProvider = Provider<AccountCompanyAccessSnapshot>((
  ref,
) {
  final auth = ref.watch(authProvider);
  final session = auth.session;
  final hasScope = authHasBusinessScope(auth);

  final hasPendingInvites = switch (auth.status) {
    AuthStatus.needsBusinessSelection ||
    AuthStatus.needsBusinessCreation ||
    AuthStatus.authenticated when session != null =>
      ref
          .watch(companyDirectoryProvider)
          .maybeWhen(
            data: (entries) => entries.any(
              (e) => e.relationship == CompanyRelationship.pendingInvite,
            ),
            orElse: () => false,
          ),
    _ => false,
  };

  final accountLicensed =
      ref.watch(accountEntitlementsProvider)?.licensed ?? false;

  return AccountCompanyAccessSnapshot(
    hasOwnedBusiness: AccountCompanyAccess.hasOwnedBusiness(session),
    showCompanySwitcher: AccountCompanyAccess.showCompanySwitcher(session),
    canCreateBusiness: AccountCompanyAccess.canCreateBusiness(
      session: session,
      hasPendingInvites: hasPendingInvites,
      accountLicensed: accountLicensed,
    ),
    shouldBlockBusinessListWhenAuthenticated:
        AccountCompanyAccess.shouldBlockBusinessListWhenAuthenticated(
          session: session,
          hasBusinessScope: hasScope,
        ),
    isSingleNonOwnerMembership: AccountCompanyAccess.isSingleNonOwnerMembership(
      session,
    ),
  );
});
