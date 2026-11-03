import 'dart:async';

import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/auth/services/auth_service.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/collaboration/application/company_directory_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_session_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_session_seeder.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_list_entry.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Seeds [CompanySession] when the user is already scoped to a business.
///
/// Updates are deferred via [ref.listen] and [Future.microtask] so we never
/// modify [companySessionProvider] during this provider's build phase.
final companySessionBootstrapProvider = Provider<void>((ref) {
  List<CompanyListEntry> readDirectory() {
    return ref.read(companyDirectoryProvider).asData?.value ?? const [];
  }

  void applySession(CompanySession session) {
    ref.read(companySessionProvider.notifier).setSession(session);
  }

  void tryBootstrap() {
    if (!ref.mounted) return;

    final auth = ref.read(authProvider);
    if (auth.status != AuthStatus.authenticated) return;
    if (!authHasBusinessScope(auth)) return;

    final session = auth.session!;
    final user = session.user;
    final existing = ref.read(companySessionProvider);
    final profile = ref.read(businessProfileProvider).value;
    final directory = readDirectory();

    if (existing != null &&
        profile != null &&
        existing.companyId == profile.id &&
        existing.companyName != profile.name) {
      final built = CompanySessionSeeder.buildSessionFromAuth(
        session: session,
        userId: user.id,
        userName: user.name ?? 'User',
        userPhone: user.phone,
        directory: directory,
        profile: profile,
      );
      if (built != null) applySession(built);
      return;
    }

    if (existing != null) return;

    if (profile != null) {
      final built = CompanySessionSeeder.buildSessionFromAuth(
        session: session,
        userId: user.id,
        userName: user.name ?? 'User',
        userPhone: user.phone,
        directory: directory,
        profile: profile,
      );
      if (built != null) applySession(built);
      return;
    }

    final summary = CompanySessionSeeder.resolveScopedBusinessSummary(session);
    if (summary != null) {
      final isOfflineDev =
          AuthService.isOfflineDevSession(session) &&
          session.businesses.isNotEmpty;
      final built = CompanySessionSeeder.buildSessionFromAuth(
        session: session,
        userId: user.id,
        userName: user.name ?? (isOfflineDev ? 'Developer' : 'User'),
        userPhone: user.phone,
        directory: directory,
      );
      if (built != null) applySession(built);
      return;
    }

    unawaited(() async {
      if (!ref.mounted) return;
      if (ref.read(companySessionProvider) != null) return;

      try {
        final service = await ref.read(businessServiceProvider.future);
        if (!ref.mounted) return;
        final businessId = await service.resolveActiveBusinessId();
        if (!ref.mounted || businessId == null || businessId.isEmpty) return;
        if (ref.read(companySessionProvider) != null) return;

        final cached = await service.readCachedBusinessProfile();
        if (!ref.mounted) return;
        if (ref.read(companySessionProvider) != null) return;

        final authNow = ref.read(authProvider);
        final userNow = authNow.session?.user;
        final authSession = authNow.session;
        if (userNow == null || authSession == null) return;

        final dir = readDirectory();

        if (cached != null && cached.id == businessId) {
          final built = CompanySessionSeeder.buildSessionFromAuth(
            session: authSession,
            userId: userNow.id,
            userName: userNow.name ?? 'User',
            userPhone: userNow.phone,
            directory: dir,
            profile: cached,
          );
          if (built != null) applySession(built);
          return;
        }

        for (final b
            in authSession.businesses) {
          if (b.id == businessId) {
            final built = CompanySessionSeeder.buildSessionFromAuth(
              session: authSession,
              userId: userNow.id,
              userName: userNow.name ?? 'User',
              userPhone: userNow.phone,
              directory: dir,
            );
            if (built != null) applySession(built);
            return;
          }
        }
      } on Object {
        // Sidebar nav fallback covers the brief gap; ignore bootstrap errors.
      }
    }());
  }

  ref
    ..listen(authProvider, (_, _) => tryBootstrap())
    ..listen(businessProfileProvider, (_, _) => tryBootstrap())
    ..listen(companyDirectoryProvider, (_, _) => tryBootstrap());

  unawaited(Future.microtask(tryBootstrap));
});
