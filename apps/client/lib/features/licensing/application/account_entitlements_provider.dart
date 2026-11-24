import 'dart:async';

import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/licensing/data/demo_business_seed_service.dart';
import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';
import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final accountEntitlementsProvider =
    NotifierProvider<AccountEntitlementsNotifier, AccountEntitlements?>(
      AccountEntitlementsNotifier.new,
    );

/// True when the account has no active subscription (including before `/me`).
final isDemoExperienceProvider = Provider<bool>((ref) {
  final entitlements = ref.watch(accountEntitlementsProvider);
  return entitlements == null || !entitlements.licensed;
});

class AccountEntitlementsNotifier extends Notifier<AccountEntitlements?> {
  @override
  AccountEntitlements? build() => null;

  Future<AccountEntitlements> refresh() async {
    final auth = ref.read(authProvider);
    final token = auth.session?.accessToken;
    if (token == null) {
      return _apply(AccountEntitlements.unlicensed);
    }

    try {
      final me = await ref.read(authRepositoryProvider).me(token);
      final fresh = me.entitlements;
      if (fresh == null) {
        // The server did not answer with entitlements: never downgrade a
        // previously verified plan because of a missing/partial response.
        return state ?? _apply(AccountEntitlements.unlicensed);
      }
      return _apply(fresh);
    } on Object {
      // Offline / server error: keep the last server-verified entitlement
      // instead of overwriting an active plan with "unlicensed".
      final previous = state;
      if (previous != null) return previous;
      return _apply(AccountEntitlements.unlicensed);
    }
  }

  void setFromLogin(AccountEntitlements? entitlements) {
    unawaited(_apply(entitlements ?? AccountEntitlements.unlicensed));
  }

  Future<AccountEntitlements> _apply(AccountEntitlements entitlements) async {
    state = entitlements;
    LicenseMutationGate.instance.setLicensed(entitlements.licensed);
    if (!entitlements.licensed) {
      await ref.read(previewSessionServiceProvider).enterPreviewMode();
    } else {
      await ref.read(previewSessionServiceProvider).exitPreviewMode();
    }
    return entitlements;
  }
}

final previewSessionServiceProvider = Provider<PreviewSessionService>((ref) {
  return PreviewSessionService(ref);
});

class PreviewSessionService {
  PreviewSessionService(this._ref);

  final Ref _ref;

  Future<void> enterPreviewMode() async {
    final db = _ref.read(appDatabaseProvider);
    await DemoBusinessSeedService(db).ensureSeeded();
  }

  Future<void> exitPreviewMode() async {}
}
