import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/collaboration/application/company_directory_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_session_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_session_seeder.dart';
import 'package:billing_baba/features/collaboration/application/members_provider.dart';
import 'package:billing_baba/features/collaboration/application/permission_service_provider.dart';
import 'package:billing_baba/features/collaboration/application/sync_share_live_sync_service.dart';
import 'package:billing_baba/features/collaboration/application/sync_share_refresh_provider.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_list_entry.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_relationship.dart';
import 'package:billing_baba/features/collaboration/domain/role_permission_registry.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reloads collaboration data when the active company changes and keeps
/// session state aligned with directory / member updates.
final collaborationScopeProvider = Provider<void>((ref) {
  ref.listen(companySessionProvider, (previous, next) {
    if (previous?.companyId == next?.companyId) return;
    ref
        .read(syncShareRefreshProvider.notifier)
        .refresh(
          trigger: SyncShareRefreshTrigger.companyChange,
        );
  });

  ref.listen(companyDirectoryProvider, (previous, next) {
    next.whenData((entries) => _guardSharedCompanySession(ref, entries));
  });

  ref.listen(membersProvider, (previous, next) {
    next.whenData((members) {
      final session = ref.read(companySessionProvider);
      if (session == null || session.isOwner) return;

      final currentMember = members
          .where((member) => member.isCurrentUser)
          .firstOrNull;
      if (currentMember == null) {
        _guardSharedCompanySession(
          ref,
          ref.read(companyDirectoryProvider).asData?.value ?? [],
        );
        return;
      }

      if (currentMember.role != session.role) {
        ref
            .read(companySessionProvider.notifier)
            .setSession(
              session.copyWith(
                role: currentMember.role,
                permissionPreset: RolePermissionRegistry.presetFor(
                  currentMember.role,
                ),
              ),
            );
        ref.invalidate(permissionServiceProvider);
      }
    });
  });
});

void _guardSharedCompanySession(
  Ref ref,
  List<CompanyListEntry> entries,
) {
  final session = ref.read(companySessionProvider);
  if (session == null || session.isOwner) return;

  final stillAccessible = entries.any(
    (entry) =>
        entry.id == session.companyId &&
        entry.source == CompanyListSource.collaborationApi &&
        !entry.relationship.isPending &&
        !entry.relationship.isExpired,
  );

  if (stillAccessible) return;

  ref.read(companySessionProvider.notifier).clear();
  _seedSessionFromProfile(ref, entries);
  ref.invalidate(permissionServiceProvider);
}

void _seedSessionFromProfile(Ref ref, List<CompanyListEntry> directory) {
  if (ref.read(companySessionProvider) != null) return;

  final auth = ref.read(authProvider);
  if (auth.status != AuthStatus.authenticated) return;
  if (!authHasBusinessScope(auth)) return;

  final profile = ref.read(businessProfileProvider).value;
  if (profile == null) return;

  final authSession = auth.session!;
  final user = authSession.user;
  final built = CompanySessionSeeder.buildSessionFromAuth(
    session: authSession,
    userId: user.id,
    userName: user.name ?? 'User',
    userPhone: user.phone,
    directory: directory,
    profile: profile,
  );
  if (built != null) {
    ref.read(companySessionProvider.notifier).setSession(built);
  }
}
