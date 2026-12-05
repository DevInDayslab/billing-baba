import 'dart:async';

import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/network/network_exception_classifier.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/auth/models/auth_session.dart';
import 'package:billing_baba/features/licensing/data/demo_business_seed_service.dart';
import 'package:billing_baba/features/licensing/data/licence_store.dart';
import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';
import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';
import 'package:billing_baba/features/licensing/domain/offline_licence_policy.dart';
import 'package:billing_baba/features/licensing/domain/signed_licence.dart';
import 'package:billing_baba/shared/utils/jwt_utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final accountEntitlementsProvider =
    NotifierProvider<AccountEntitlementsNotifier, AccountEntitlements?>(
      AccountEntitlementsNotifier.new,
    );

/// What the stored signed licence allows when the server cannot be reached.
/// [LicenceFull] whenever the last `/auth/me` succeeded.
final offlineLicenceStateProvider =
    NotifierProvider<OfflineLicenceStateNotifier, OfflineLicenceState>(
      OfflineLicenceStateNotifier.new,
    );

class OfflineLicenceStateNotifier extends Notifier<OfflineLicenceState> {
  @override
  OfflineLicenceState build() => const LicenceFull();

  // Notifier API: callers write `.set(state)`.
  // ignore: use_setters_to_change_properties
  void set(OfflineLicenceState value) => state = value;
}

/// Access token of the signed-in session (overridable in tests).
final licenceAccessTokenProvider = Provider<String?>(
  (ref) => ref.watch(authProvider.select((s) => s.session?.accessToken)),
);

/// Renews the access token (returns the new token, or null) when `/auth/me`
/// answers 401 because the in-memory token expired, e.g. after days offline.
final licenceAccessTokenRenewerProvider = Provider<Future<String?> Function()>(
  (ref) => () async {
    final session = await ref.read(authProvider.notifier).refreshAccessToken();
    return session?.accessToken;
  },
);

/// Clock used by the offline licence policy (overridable in tests).
final licenceClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

final signedLicenceVerifierProvider = Provider<SignedLicenceVerifier>(
  (ref) => SignedLicenceVerifier(),
);

/// True when the account has no active subscription (including before `/me`).
///
/// Never true while the app is read-only only because it could not confirm the
/// licence online: a paying user who is offline must not see preview/subscribe
/// screens or the demo business.
final isDemoExperienceProvider = Provider<bool>((ref) {
  if (ref.watch(offlineLicenceStateProvider) is LicenceReadOnly) return false;
  final entitlements = ref.watch(accountEntitlementsProvider);
  return entitlements == null || !entitlements.licensed;
});

class AccountEntitlementsNotifier extends Notifier<AccountEntitlements?> {
  /// Whether the most recent `/auth/me` succeeded (the server is authoritative).
  bool _lastServerOk = false;

  /// The server confirmed an active plan during this app session.
  bool _confirmedOnline = false;
  DateTime? _lastRefreshKick;

  static const _refreshKickGap = Duration(minutes: 5);

  @override
  AccountEntitlements? build() => null;

  DateTime _now() => ref.read(licenceClockProvider)().toUtc();

  Future<AccountEntitlements> refresh() async {
    final token = ref.read(licenceAccessTokenProvider);
    if (token == null) {
      return _apply(AccountEntitlements.unlicensed);
    }

    var accessToken = token;
    MeResponse me;
    try {
      me = await ref.read(authRepositoryProvider).me(accessToken);
    } on DioException catch (e) {
      if (e.response?.statusCode != 401) return _onServerUnreachable(token, e);
      // The in-memory access token expired (e.g. after days offline): renew
      // it once and ask again, so reconnecting lifts read-only.
      final renewed = await ref.read(licenceAccessTokenRenewerProvider)();
      if (renewed == null || renewed.isEmpty) {
        return _onServerUnreachable(token, e);
      }
      accessToken = renewed;
      try {
        me = await ref.read(authRepositoryProvider).me(accessToken);
      } on Object catch (retryError) {
        return _onServerUnreachable(accessToken, retryError);
      }
    } on Object catch (e) {
      return _onServerUnreachable(token, e);
    }

    _lastServerOk = true;
    final fresh = me.entitlements;
    if (fresh == null) {
      // The server did not answer with entitlements: never downgrade a
      // previously verified plan because of a missing/partial response. The
      // server was reachable, though, so being offline is no longer a reason
      // to stay read-only (a plan that has ended still is).
      final offline = ref.read(offlineLicenceStateProvider);
      if (offline == const LicenceReadOnly(ReadOnlyReason.planEnded)) {
        return state ?? AccountEntitlements.unlicensed;
      }
      ref.read(offlineLicenceStateProvider.notifier).set(const LicenceFull());
      return _apply(state ?? AccountEntitlements.unlicensed);
    }
    _confirmedOnline = fresh.licensed;
    await _acceptServerLicence(
      me.licenceToken,
      accountId: JwtUtils.accountId(accessToken),
    );
    return _apply(fresh);
  }

  /// `/auth/me` failed. With no connection the stored signed licence decides.
  /// A server error while connected does not take away a plan the server
  /// confirmed earlier in this session.
  Future<AccountEntitlements> _onServerUnreachable(
    String token,
    Object error,
  ) async {
    final offline = NetworkExceptionClassifier.isConnectivityError(error);
    if (!offline && _confirmedOnline && state?.licensed == true) {
      return state!;
    }
    _lastServerOk = false;
    await _applyStoredLicence(accountId: JwtUtils.accountId(token));
    return state ?? AccountEntitlements.unlicensed;
  }

  /// Cold start: apply the stored signed licence before the first screen,
  /// without a network call. A background [refresh] follows.
  Future<void> restoreFromDevice({required String accountId}) async {
    await _applyStoredLicence(accountId: accountId);
  }

  /// The device lost its connection: stop trusting the last server answer.
  void connectivityLost() {
    _lastServerOk = false;
    _confirmedOnline = false;
  }

  /// Re-checks the stored licence against the clock (timer / resume). No
  /// network call unless the result needs the server to confirm it.
  Future<void> reevaluate() async {
    final token = ref.read(licenceAccessTokenProvider);
    if (token == null) return;
    final accountId = JwtUtils.accountId(token);

    if (_lastServerOk) {
      // Online: the server decides, except that a plan whose end time has
      // just passed must stop writes at once (then ask the server).
      final current = state;
      if (current == null || !current.licensed) return;
      final evaluated = await _evaluateStored(accountId);
      if (evaluated.licence == null) {
        // No signed licence to measure against: the device clock alone is not
        // trusted to stop writes. Ask the server once the end looks passed.
        final serverEnd = DateTime.tryParse(current.expiresAt ?? '');
        if (serverEnd != null && !_now().isBefore(serverEnd)) {
          await _kickRefresh();
        }
        return;
      }
      final ended =
          evaluated.state == const LicenceReadOnly(ReadOnlyReason.planEnded);
      if (!ended) {
        // A check that has gone stale while online (no other trigger asked
        // the server for days): ask again rather than drift into read-only.
        final stale =
            evaluated.state is LicenceWarning ||
            evaluated.state ==
                const LicenceReadOnly(ReadOnlyReason.offlineTooLong);
        if (stale) await _kickRefresh();
        return;
      }
      _setReadOnly(ReadOnlyReason.planEnded);
      await refresh();
      return;
    }

    final result = await _applyStoredLicence(accountId: accountId);
    if (result is! LicenceFull) await _kickRefresh();
  }

  Future<void> _kickRefresh() async {
    final now = _now();
    final last = _lastRefreshKick;
    if (last != null && now.difference(last) < _refreshKickGap) return;
    _lastRefreshKick = now;
    await refresh();
  }

  Future<LicenceStore?> _store() async {
    try {
      return await ref.read(licenceStoreProvider.future);
    } on Object {
      return null;
    }
  }

  Future<void> _acceptServerLicence(
    String? token, {
    required String? accountId,
  }) async {
    if (token != null && accountId != null) {
      final licence = await ref
          .read(signedLicenceVerifierProvider)
          .verify(token, expectedAccountId: accountId);
      if (licence != null) {
        final store = await _store();
        await store?.saveVerified(token);
        await store?.deleteLegacyUnsignedCache();
      }
    }
    ref.read(offlineLicenceStateProvider.notifier).set(const LicenceFull());
  }

  Future<({OfflineLicenceState state, SignedLicence? licence})> _evaluateStored(
    String? accountId,
  ) async {
    final store = await _store();
    final stored = await store?.load();
    final licence = accountId == null
        ? null
        : await ref
              .read(signedLicenceVerifierProvider)
              .verify(stored?.token, expectedAccountId: accountId);
    final result = evaluateOfflineLicence(
      licence: licence,
      deviceTimeAtVerify: stored?.deviceTimeAtVerify,
      latestSeen: stored?.latestSeen,
      now: _now(),
    );
    // Only after evaluating, so a clock moved back is caught first.
    await store?.touchLatestSeen();
    return (state: result, licence: licence);
  }

  Future<OfflineLicenceState> _applyStoredLicence({
    required String? accountId,
  }) async {
    final evaluated = await _evaluateStored(accountId);
    final result = evaluated.state;
    final licence = evaluated.licence;
    if (result is LicenceReadOnly) {
      _setReadOnly(result.reason);
      return result;
    }
    ref.read(offlineLicenceStateProvider.notifier).set(result);
    if (licence != null && state?.licensed != true) {
      state = _fromLicence(licence);
    }
    LicenseMutationGate.instance
      ..setLicensed(true)
      ..setOfflineReadOnly(null);
    return result;
  }

  void _setReadOnly(ReadOnlyReason reason) {
    ref.read(offlineLicenceStateProvider.notifier).set(LicenceReadOnly(reason));
    LicenseMutationGate.instance
      ..setLicensed(false)
      ..setOfflineReadOnly(reason);
  }

  static AccountEntitlements _fromLicence(SignedLicence licence) {
    final expiresAt = licence.expiresAt;
    return AccountEntitlements(
      licensed: licence.licensed,
      plan: licence.plan,
      planName: licence.plan,
      status: 'active',
      expiresAt: expiresAt?.toIso8601String(),
      gstCompanyLimit: AccountEntitlements.unlicensed.gstCompanyLimit,
      gstCompanyCount: 0,
      maxGstCompaniesReached: false,
    );
  }

  void setFromLogin(AccountEntitlements? entitlements) {
    unawaited(_apply(entitlements ?? AccountEntitlements.unlicensed));
  }

  Future<AccountEntitlements> _apply(AccountEntitlements entitlements) async {
    state = entitlements;
    LicenseMutationGate.instance
      ..setLicensed(entitlements.licensed)
      ..setOfflineReadOnly(null);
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
