import 'package:billing_baba/features/auth/models/auth_session.dart';
import 'package:billing_baba/features/auth/models/business_summary.dart';
import 'package:billing_baba/features/business/models/business_model.dart'
    as business;
import 'package:billing_baba/features/business/models/business_profile_model.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_list_entry.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_relationship.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_session.dart';
import 'package:billing_baba/features/collaboration/domain/models/role.dart';
import 'package:billing_baba/features/collaboration/domain/role_permission_registry.dart';
import 'package:billing_baba/shared/utils/jwt_utils.dart';

/// Builds [CompanySession] from auth + directory data (owner vs collaborator).
abstract final class CompanySessionSeeder {
  static CompanyListEntry? findDirectoryEntry(
    List<CompanyListEntry> directory,
    String businessId,
  ) {
    for (final entry in directory) {
      if (entry.id == businessId) return entry;
    }
    return null;
  }

  static BusinessSummary? resolveScopedBusinessSummary(AuthSession session) {
    if (session.businesses.isEmpty) return null;

    final jwtBusinessId = JwtUtils.businessId(session.accessToken);
    if (jwtBusinessId != null && jwtBusinessId.isNotEmpty) {
      for (final b in session.businesses) {
        if (b.id == jwtBusinessId) return b;
      }
    }

    if (session.businesses.length == 1) {
      return session.businesses.first;
    }

    return session.businesses.first;
  }

  static CompanyListEntry entryFromSummary(
    BusinessSummary summary, {
    CompanyListEntry? directoryEntry,
  }) {
    if (directoryEntry != null && directoryEntry.id == summary.id) {
      return directoryEntry;
    }

    if (summary.role == 'owner') {
      return CompanyListEntry(
        id: summary.id,
        name: summary.name,
        relationship: CompanyRelationship.owner,
        syncStatus: business.SyncStatus.on,
        source: CompanyListSource.apiOwned,
        gstin: summary.gstin,
      );
    }

    return CompanyListEntry(
      id: summary.id,
      name: summary.name,
      relationship: directoryEntry?.relationship ?? CompanyRelationship.member,
      role: directoryEntry?.role ?? Role.biller,
      syncStatus: business.SyncStatus.on,
      source: directoryEntry?.source ?? CompanyListSource.collaborationApi,
      ownerName: directoryEntry?.ownerName,
      ownerPhone: directoryEntry?.ownerPhone,
      gstin: summary.gstin ?? directoryEntry?.gstin,
      logoUrl: directoryEntry?.logoUrl,
    );
  }

  static CompanyListEntry entryFromProfile(BusinessProfileModel profile) {
    return CompanyListEntry(
      id: profile.id,
      name: profile.name,
      relationship: CompanyRelationship.owner,
      syncStatus: business.SyncStatus.on,
      source: CompanyListSource.apiOwned,
      gstin: profile.gstin,
      phone: profile.phone,
      email: profile.email,
      address: profile.address,
      logoUrl: profile.logoUrl,
    );
  }

  static CompanySession buildSession({
    required CompanyListEntry entry,
    required String userId,
    required String userName,
    required String userPhone,
    required BusinessSummary? scopedSummary,
  }) {
    final isOwner =
        scopedSummary?.role == 'owner' ||
        entry.relationship.isOwner;

    if (isOwner) {
      return CompanySession.owner(
        entry: entry.copyWith(
          relationship: CompanyRelationship.owner,
          source: CompanyListSource.apiOwned,
        ),
        userId: userId,
        userName: userName,
        userPhone: userPhone,
      );
    }

    final role = entry.role ?? Role.biller;
    return CompanySession.shared(
      entry: entry,
      userId: userId,
      userName: userName,
      userPhone: userPhone,
      preset: RolePermissionRegistry.presetFor(role),
    );
  }

  static CompanySession? buildSessionFromAuth({
    required AuthSession session,
    required String userId,
    required String userName,
    required String userPhone,
    List<CompanyListEntry> directory = const [],
    BusinessProfileModel? profile,
  }) {
    BusinessSummary? summary;
    CompanyListEntry? entry;

    if (profile != null) {
      summary = null;
      for (final b in session.businesses) {
        if (b.id == profile.id) {
          summary = b;
          break;
        }
      }
      summary ??= resolveScopedBusinessSummary(session);
      final directoryEntry = findDirectoryEntry(directory, profile.id);
      if (summary?.role == 'owner') {
        entry = entryFromProfile(profile);
      } else {
        entry = entryFromSummary(
          BusinessSummary(
            id: profile.id,
            name: profile.name,
            role: summary?.role ?? 'staff',
            gstin: profile.gstin,
          ),
          directoryEntry: directoryEntry,
        );
      }
    } else {
      summary = resolveScopedBusinessSummary(session);
      if (summary == null) return null;
      final directoryEntry = findDirectoryEntry(directory, summary.id);
      entry = entryFromSummary(summary, directoryEntry: directoryEntry);
    }

    return buildSession(
      entry: entry,
      userId: userId,
      userName: userName,
      userPhone: userPhone,
      scopedSummary: summary,
    );
  }
}
