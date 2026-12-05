import 'dart:async';
import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/licensing/data/demo_business_seed_service.dart';
import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';
import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';
import 'package:billing_baba/features/licensing/domain/offline_license_policy.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final accountEntitlementsProvider =
    NotifierProvider<AccountEntitlementsNotifier, AccountEntitlements?>(
      AccountEntitlementsNotifier.new,
    );

/// Set while the plan comes from the saved copy because the server could not
/// be reached; null once the server has confirmed it this session.
final offlineLicenseStateProvider =
    NotifierProvider<OfflineLicenseStateNotifier, OfflineLicenseState?>(
      OfflineLicenseStateNotifier.new,
    );

class OfflineLicenseStateNotifier extends Notifier<OfflineLicenseState?> {
  @override
  OfflineLicenseState? build() => null;

  void update(OfflineLicenseState? value) => state = value;
}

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
    final phone = auth.session?.user.phone;
    if (token == null) {
      return _apply(AccountEntitlements.unlicensed);
    }

    // Cold start: use the saved plan straight away so editing is not blocked
    // (and preview mode not set up) while the server answers.
    if (state == null) {
      final saved = await _savedPlan(phone: phone);
      if (saved != null) await _apply(saved);
    }

    try {
      final me = await ref.read(authRepositoryProvider).me(token);
      final fresh = me.entitlements;
      if (fresh == null) {
        // The server did not answer with entitlements: never downgrade a
        // previously verified plan because of a missing/partial response.
        return state ?? _apply(AccountEntitlements.unlicensed);
      }
      await _saveCache(fresh, phone: phone);
      ref.read(offlineLicenseStateProvider.notifier).update(null);
      return _apply(fresh);
    } on Object {
      // Offline / server error: the saved plan decides, within the offline
      // policy (see [OfflineLicensePolicy]).
      final saved = await _savedPlan(phone: phone);
      if (saved != null) return _apply(saved);
      // A saved plan the policy refused (offline too long, or expired past
      // the grace period) stops editing until the server is reached.
      if (_hasSavedPlan) return _apply(AccountEntitlements.unlicensed);
      return state ?? _apply(AccountEntitlements.unlicensed);
    }
  }

  bool _hasSavedPlan = false;

  /// The saved plan if the offline policy still allows it; records the
  /// offline state for the banner either way.
  Future<AccountEntitlements?> _savedPlan({required String? phone}) async {
    final cached = await _loadCache(phone: phone);
    _hasSavedPlan = cached != null;
    if (cached == null) return null;
    final policy = OfflineLicensePolicy.evaluate(
      cached: cached.entitlements,
      verifiedAt: cached.verifiedAt,
      now: DateTime.now(),
    );
    ref.read(offlineLicenseStateProvider.notifier).update(policy);
    return policy.canEdit ? cached.entitlements : null;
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
          'verified_at': DateTime.now().toUtc().toIso8601String(),
        }),
      );
    } on Object {
      // Caching is best-effort.
    }
  }

  Future<_SavedPlan?> _loadCache({required String? phone}) async {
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
      return _SavedPlan(
        entitlements,
        DateTime.tryParse(decoded['verified_at'] as String? ?? ''),
      );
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

class _SavedPlan {
  const _SavedPlan(this.entitlements, this.verifiedAt);

  final AccountEntitlements entitlements;
  final DateTime? verifiedAt;
}
