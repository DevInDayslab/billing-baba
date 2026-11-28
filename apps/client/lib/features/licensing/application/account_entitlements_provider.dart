import 'dart:async';
import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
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
      await _saveCache(fresh, phone: auth.session?.user.phone);
      return _apply(fresh);
    } on Object {
      // Offline / server error: keep the last server-verified entitlement
      // instead of overwriting an active plan with "unlicensed".
      final previous = state;
      if (previous != null) return previous;
      // Cold start offline: fall back to the last verified plan for this
      // account (ignored once it has expired).
      final cached = await _loadCache(phone: auth.session?.user.phone);
      return _apply(cached ?? AccountEntitlements.unlicensed);
    }
  }

  static String _last10(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    return digits.length > 10 ? digits.substring(digits.length - 10) : digits;
  }

  Future<void> _saveCache(
    AccountEntitlements entitlements, {
    required String? phone,
  }) async {
    try {
      final storage = await ref.read(storageServiceProvider.future);
      await storage.write(
        StorageKeys.cachedEntitlements,
        jsonEncode({
          'phone': phone ?? '',
          'entitlements': entitlements.toJson(),
        }),
      );
    } on Object {
      // Caching is best-effort.
    }
  }

  Future<AccountEntitlements?> _loadCache({required String? phone}) async {
    try {
      final storage = await ref.read(storageServiceProvider.future);
      final raw = storage.read(StorageKeys.cachedEntitlements);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final cachedPhone = _last10(decoded['phone'] as String? ?? '');
      if (cachedPhone.isEmpty || cachedPhone != _last10(phone ?? '')) {
        return null;
      }
      final data = decoded['entitlements'];
      if (data is! Map<String, dynamic>) return null;
      final entitlements = AccountEntitlements.fromJson(data);
      if (!entitlements.licensed) return null;
      final expiry = DateTime.tryParse(entitlements.expiresAt ?? '');
      if (expiry != null && !expiry.isAfter(DateTime.now())) return null;
      return entitlements;
    } on Object {
      return null;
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
