import 'package:billing_baba/features/auth/models/auth_session.dart';
import 'package:billing_baba/features/auth/models/business_summary.dart';

/// Rules for company picker, switcher, and create-business visibility.
abstract final class AccountCompanyAccess {
  static bool hasOwnedBusiness(AuthSession? session) {
    if (session == null) return false;
    return session.businesses.any((b) => b.role == 'owner');
  }

  static int joinedMembershipCount(AuthSession? session) {
    return session?.businesses.length ?? 0;
  }

  /// Show Switch Company / Manage Companies when user owns a business or
  /// belongs to more than one company.
  static bool showCompanySwitcher(AuthSession? session) {
    if (session == null) return false;
    return hasOwnedBusiness(session) || joinedMembershipCount(session) > 1;
  }

  /// Block navigating to the business list while authenticated and scoped to
  /// a single shared company (member-only lock).
  static bool shouldBlockBusinessListWhenAuthenticated({
    required AuthSession? session,
    required bool hasBusinessScope,
  }) {
    if (session == null || !hasBusinessScope) return false;
    return !showCompanySwitcher(session);
  }

  static int ownedBusinessCount(AuthSession? session) {
    if (session == null) return 0;
    return session.businesses.where((b) => b.role == 'owner').length;
  }

  static bool canCreateBusiness({
    required AuthSession? session,
    bool hasPendingInvites = false,
    bool accountLicensed = false,
  }) {
    if (session == null) return false;
    if (hasPendingInvites) return false;

    if (ownedBusinessCount(session) > 0) {
      return accountLicensed;
    }

    if (session.businesses.isNotEmpty && !hasOwnedBusiness(session)) {
      return false;
    }

    return true;
  }

  static BusinessSummary? scopedBusinessSummary(AuthSession session) {
    for (final b in session.businesses) {
      if (b.role != 'owner') return b;
    }
    if (session.businesses.length == 1) {
      return session.businesses.first;
    }
    return null;
  }

  static bool isSingleNonOwnerMembership(AuthSession? session) {
    if (session == null) return false;
    if (hasOwnedBusiness(session)) return false;
    return joinedMembershipCount(session) == 1 &&
        session.businesses.first.role != 'owner';
  }
}

/// Snapshot of [AccountCompanyAccess] for UI and routing.
class AccountCompanyAccessSnapshot {
  const AccountCompanyAccessSnapshot({
    required this.hasOwnedBusiness,
    required this.showCompanySwitcher,
    required this.canCreateBusiness,
    required this.shouldBlockBusinessListWhenAuthenticated,
    required this.isSingleNonOwnerMembership,
  });

  final bool hasOwnedBusiness;
  final bool showCompanySwitcher;
  final bool canCreateBusiness;
  final bool shouldBlockBusinessListWhenAuthenticated;
  final bool isSingleNonOwnerMembership;
}
