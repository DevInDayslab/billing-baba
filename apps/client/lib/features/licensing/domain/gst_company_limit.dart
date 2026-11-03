import 'package:billing_baba/features/auth/models/business_summary.dart';
import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';

/// Account-level cap on companies that may have a GSTIN (non-GST companies are unlimited).
abstract final class GstCompanyLimit {
  static const defaultLimit = 2;

  static String limitReachedMessage(int limit) =>
      'Your plan allows GST on at most $limit ${limit == 1 ? 'company' : 'companies'}. '
      'You can still create unlimited companies without GST.';

  static String fieldBlockedHint(int limit) =>
      'GST limit reached ($limit max). Leave GSTIN blank to create a non-GST company.';

  static int countOwnedGstCompanies(Iterable<BusinessSummary> businesses) {
    var count = 0;
    for (final business in businesses) {
      if (business.role != 'owner') continue;
      final gstin = business.gstin?.trim();
      if (gstin != null && gstin.isNotEmpty) count++;
    }
    return count;
  }

  static int effectiveGstCompanyCount({
    required AccountEntitlements? entitlements,
    Iterable<BusinessSummary>? ownedBusinesses,
  }) {
    final fromServer = entitlements?.gstCompanyCount ?? 0;
    if (ownedBusinesses == null) return fromServer;
    final local = countOwnedGstCompanies(ownedBusinesses);
    return local > fromServer ? local : fromServer;
  }

  static int resolveLimit(AccountEntitlements? entitlements) =>
      entitlements?.gstCompanyLimit ?? defaultLimit;

  static bool isLimitReached({
    required AccountEntitlements? entitlements,
    Iterable<BusinessSummary>? ownedBusinesses,
  }) {
    final limit = resolveLimit(entitlements);
    return effectiveGstCompanyCount(
          entitlements: entitlements,
          ownedBusinesses: ownedBusinesses,
        ) >=
        limit;
  }

  static bool canAttachGstOnCreate({
    required AccountEntitlements? entitlements,
    Iterable<BusinessSummary>? ownedBusinesses,
    required String? gstin,
  }) {
    final normalized = gstin?.trim();
    if (normalized == null || normalized.isEmpty) return true;
    return !isLimitReached(
      entitlements: entitlements,
      ownedBusinesses: ownedBusinesses,
    );
  }

  static bool canAttachGstOnProfileUpdate({
    required AccountEntitlements? entitlements,
    Iterable<BusinessSummary>? ownedBusinesses,
    required String? existingGstin,
    required String? newGstin,
  }) {
    final existing = existingGstin?.trim();
    if (existing != null && existing.isNotEmpty) return true;

    return canAttachGstOnCreate(
      entitlements: entitlements,
      ownedBusinesses: ownedBusinesses,
      gstin: newGstin,
    );
  }

  static String? validateGstAttachment({
    required AccountEntitlements? entitlements,
    Iterable<BusinessSummary>? ownedBusinesses,
    required String? existingGstin,
    required String? newGstin,
  }) {
    if (canAttachGstOnProfileUpdate(
      entitlements: entitlements,
      ownedBusinesses: ownedBusinesses,
      existingGstin: existingGstin,
      newGstin: newGstin,
    )) {
      return null;
    }
    return limitReachedMessage(resolveLimit(entitlements));
  }
}
