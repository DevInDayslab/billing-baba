import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/collaboration/application/account_company_access.dart';
import 'package:billing_baba/features/collaboration/application/company_directory_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_session_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_session_seeder.dart';
import 'package:billing_baba/features/collaboration/application/company_session_service_provider.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_list_entry.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_relationship.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Runs [CompanySessionService.openCompany] after login for a single shared
/// membership so local scope, sync, and permissions match the list "Open" flow.
Future<void> ensureCollaboratorCompanyOpened(Ref ref) async {
  if (!ref.mounted) return;

  final auth = ref.read(authProvider);
  if (auth.status != AuthStatus.authenticated) return;
  if (!AccountCompanyAccess.isSingleNonOwnerMembership(auth.session)) return;

  final authSession = auth.session!;
  final summary = authSession.businesses.first;

  final existing = ref.read(companySessionProvider);
  if (existing != null &&
      existing.companyId == summary.id &&
      !existing.isOwner) {
    return;
  }

  List<CompanyListEntry> directory;
  try {
    directory = await ref.read(companyDirectoryProvider.future);
  } on Object {
    directory = const [];
  }
  if (!ref.mounted) return;

  final directoryEntry = CompanySessionSeeder.findDirectoryEntry(
    directory,
    summary.id,
  );
  final entry = CompanySessionSeeder.entryFromSummary(
    summary,
    directoryEntry: directoryEntry,
  );

  if (entry.relationship.isPending || entry.relationship.isExpired) return;

  try {
    final sessionService = await ref.read(companySessionServiceProvider.future);
    if (!ref.mounted) return;
    await sessionService.openCompany(entry);
  } on Object {
    // Bootstrap + cold start warm may still allow limited use; retry on next auth tick.
  }
}
