import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/auth/data/account_deletion_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final accountDeletionRepositoryProvider =
    FutureProvider<AccountDeletionRepository>((ref) async {
      final api = await ref.watch(apiClientProvider.future);
      return AccountDeletionRepository(api.dio);
    });

/// Pending deletion of the signed-in account (drives the warning banner).
///
/// Unknown (offline, not signed in, request failed) reads as "none", so the
/// banner never blocks the app.
final accountDeletionProvider =
    AsyncNotifierProvider<AccountDeletionNotifier, AccountDeletionStatus>(
      AccountDeletionNotifier.new,
    );

class AccountDeletionNotifier extends AsyncNotifier<AccountDeletionStatus> {
  @override
  Future<AccountDeletionStatus> build() async {
    // Re-check whenever the signed-in account changes.
    final accountId = ref.watch(
      authProvider.select((auth) => auth.session?.user.id),
    );
    if (accountId == null || accountId.isEmpty || accountId == 'offline') {
      return AccountDeletionStatus.none;
    }
    try {
      final repository = await ref.read(
        accountDeletionRepositoryProvider.future,
      );
      return await repository.status();
    } on Object {
      return AccountDeletionStatus.none;
    }
  }

  /// Schedules deletion. Errors are thrown to the caller (shown in the UI).
  Future<AccountDeletionStatus> request(
    AccountOwnerVerification verification,
  ) async {
    final repository = await ref.read(accountDeletionRepositoryProvider.future);
    final status = await repository.request(verification);
    state = AsyncData(status);
    return status;
  }

  /// Cancels a pending deletion. Errors are thrown to the caller.
  Future<AccountDeletionStatus> cancel(
    AccountOwnerVerification verification,
  ) async {
    final repository = await ref.read(accountDeletionRepositoryProvider.future);
    final status = await repository.cancel(verification);
    state = AsyncData(status);
    return status;
  }
}
