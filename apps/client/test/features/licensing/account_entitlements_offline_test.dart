import 'dart:async';
import 'dart:convert';

import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/auth/models/account_profile.dart';
import 'package:billing_baba/features/auth/models/auth_session.dart';
import 'package:billing_baba/features/auth/models/auth_user.dart';
import 'package:billing_baba/features/auth/repositories/auth_repository.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/licensing/data/licence_store.dart';
import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';
import 'package:billing_baba/features/licensing/domain/license_mutation_gate.dart';
import 'package:billing_baba/features/licensing/domain/offline_licence_policy.dart';
import 'package:billing_baba/features/licensing/domain/signed_licence.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'licence_test_fakes.dart';
import 'licence_test_tokens.dart';

String _accessToken(String accountId) {
  String part(Object v) =>
      base64Url.encode(utf8.encode(jsonEncode(v))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({'account_id': accountId})}.sig';
}

AccountEntitlements _entitlements({
  bool licensed = true,
  String? expiresAt = '2027-01-31T00:00:00.000Z',
}) => AccountEntitlements(
  licensed: licensed,
  plan: licensed ? 'pro' : 'no_plan',
  planName: licensed ? 'Pro' : 'No Plan',
  status: 'active',
  expiresAt: expiresAt,
  gstCompanyLimit: 2,
  gstCompanyCount: 1,
  maxGstCompaniesReached: false,
);

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository() : super(dio: Dio());

  bool offline = false;
  bool serverError = false;

  /// Access tokens the server rejects with 401 (expired).
  final rejected = <String>{};
  AccountEntitlements? entitlements = _entitlements();
  String? licenceToken;
  int meCalls = 0;

  /// When set, `me` waits for it before answering.
  Completer<void>? hold;

  @override
  Future<MeResponse> me(String accessToken) async {
    meCalls++;
    final wait = hold;
    if (wait != null) await wait.future;
    if (offline) {
      throw DioException(
        requestOptions: RequestOptions(path: '/auth/me'),
        type: DioExceptionType.connectionError,
      );
    }
    final status = rejected.contains(accessToken)
        ? 401
        : (serverError ? 500 : null);
    if (status != null) {
      throw DioException(
        requestOptions: RequestOptions(path: '/auth/me'),
        response: Response(
          requestOptions: RequestOptions(path: '/auth/me'),
          statusCode: status,
        ),
        type: DioExceptionType.badResponse,
      );
    }
    return MeResponse(
      user: const AuthUser(id: 'u1', phone: '919999999999'),
      businesses: const [],
      profile: const AccountProfile(phone: '919999999999'),
      entitlements: entitlements,
      licenceToken: licenceToken,
    );
  }
}

class _FakePreview extends PreviewSessionService {
  _FakePreview(super.ref);

  int entered = 0;

  @override
  Future<void> enterPreviewMode() async {
    entered++;
  }
}

void main() {
  final t = DateTime.utc(2026, 12, 5, 10);
  late DateTime now;
  late _FakeAuthRepository repo;
  late LicenceTestSigner signer;
  late MemoryStorage storage;
  late MemoryClockFile clockFile;
  late ProviderContainer container;
  _FakePreview? preview;
  var renewCalls = 0;
  String? renewedToken;

  Future<String> tokenAt(DateTime verifiedAt, {String? expiresAt}) =>
      signer.sign(
        accountId: 'acc-1',
        verifiedAt: verifiedAt.toIso8601String(),
        expiresAt: expiresAt ?? '2027-01-31T00:00:00.000Z',
      );

  setUp(() async {
    now = t;
    renewCalls = 0;
    renewedToken = null;
    repo = _FakeAuthRepository();
    signer = await LicenceTestSigner.create(keyId: 'k1');
    storage = MemoryStorage();
    clockFile = MemoryClockFile();
    LicenseMutationGate.instance.setLicensed(false);
    LicenseMutationGate.instance.setOfflineReadOnly(null);
    container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(repo),
        licenceAccessTokenProvider.overrideWithValue(_accessToken('acc-1')),
        licenceAccessTokenRenewerProvider.overrideWithValue(() async {
          renewCalls++;
          return renewedToken;
        }),
        licenceClockProvider.overrideWithValue(() => now),
        signedLicenceVerifierProvider.overrideWithValue(
          SignedLicenceVerifier(publicKeys: {'k1': signer.publicKeyBytes}),
        ),
        licenceStoreProvider.overrideWith(
          (ref) async => LicenceStore(
            storage: storage,
            clockFile: clockFile,
            clock: () => now,
          ),
        ),
        previewSessionServiceProvider.overrideWith(
          (ref) => preview = _FakePreview(ref),
        ),
      ],
    );
    addTearDown(container.dispose);
  });

  AccountEntitlementsNotifier notifier() =>
      container.read(accountEntitlementsProvider.notifier);
  OfflineLicenceState offlineState() =>
      container.read(offlineLicenceStateProvider);

  Future<void> goOnlineAt(DateTime at, {String? expiresAt}) async {
    now = at;
    repo
      ..offline = false
      ..licenceToken = await tokenAt(at, expiresAt: expiresAt);
    await notifier().refresh();
  }

  test('online with a valid token saves it and is full', () async {
    await goOnlineAt(t);
    expect(storage.secure['signed_licence_token'], isNotNull);
    expect(offlineState(), const LicenceFull());
    expect(LicenseMutationGate.instance.isLicensed, isTrue);
    expect(LicenseMutationGate.instance.offlineReadOnlyReason, isNull);
  });

  test('offline 15 days after the check warns with 3 days left', () async {
    await goOnlineAt(t);
    repo.offline = true;
    now = t.add(const Duration(days: 14, hours: 1));
    await notifier().refresh();
    expect(
      offlineState(),
      const LicenceWarning(daysOffline: 14, daysLeft: 3),
    );
    expect(LicenseMutationGate.instance.isLicensed, isTrue);
  });

  test('offline 17 days after the check is read-only, no preview', () async {
    await goOnlineAt(t);
    final previewBefore = preview?.entered ?? 0;
    repo.offline = true;
    now = t.add(const Duration(days: 17, hours: 1));
    await notifier().refresh();
    expect(
      offlineState(),
      const LicenceReadOnly(ReadOnlyReason.offlineTooLong),
    );
    expect(LicenseMutationGate.instance.isLicensed, isFalse);
    expect(
      LicenseMutationGate.instance.offlineReadOnlyReason,
      ReadOnlyReason.offlineTooLong,
    );
    expect(preview?.entered ?? 0, previewBefore);
    expect(container.read(isDemoExperienceProvider), isFalse);
  });

  test('offline with no stored token is read-only (not verified)', () async {
    repo.offline = true;
    await notifier().refresh();
    expect(
      offlineState(),
      const LicenceReadOnly(ReadOnlyReason.notVerified),
    );
    expect(LicenseMutationGate.instance.isLicensed, isFalse);
    expect(preview?.entered ?? 0, 0);
    expect(container.read(isDemoExperienceProvider), isFalse);
  });

  test('old unsigned cache is deleted after the first token', () async {
    storage.local['cached_entitlements'] = '{"phone":"x"}';
    await goOnlineAt(t);
    expect(storage.local.containsKey('cached_entitlements'), isFalse);
  });

  test('online without licence_token follows the server', () async {
    repo.licenceToken = null;
    final result = await notifier().refresh();
    expect(result.licensed, isTrue);
    expect(LicenseMutationGate.instance.isLicensed, isTrue);
    expect(storage.secure.containsKey('signed_licence_token'), isFalse);
  });

  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  test(
    'plan end passes while the app is open: read-only, then server',
    () async {
      await goOnlineAt(t, expiresAt: '2026-12-05T11:00:00.000Z');
      repo.entitlements = _entitlements(
        licensed: false,
        expiresAt: '2026-12-05T11:00:00.000Z',
      );
      final callsBefore = repo.meCalls;
      final previewBefore = preview?.entered ?? 0;
      final hold = repo.hold = Completer<void>();
      now = t.add(const Duration(hours: 1, minutes: 1));
      final done = notifier().reevaluate();
      await settle();

      // Writes stop at once, before the server answers.
      expect(repo.meCalls, callsBefore + 1);
      expect(LicenseMutationGate.instance.isLicensed, isFalse);
      expect(
        LicenseMutationGate.instance.offlineReadOnlyReason,
        ReadOnlyReason.planEnded,
      );
      expect(offlineState(), const LicenceReadOnly(ReadOnlyReason.planEnded));
      expect(preview?.entered ?? 0, previewBefore);

      // Then the server's answer takes over: the usual renew/preview flow.
      hold.complete();
      await done;
      expect(offlineState(), const LicenceFull());
      expect(LicenseMutationGate.instance.isLicensed, isFalse);
      expect(LicenseMutationGate.instance.offlineReadOnlyReason, isNull);
      expect(preview?.entered ?? 0, previewBefore + 1);
    },
  );

  test('online without a signed token, device clock past the plan end asks '
      'the server instead of locking', () async {
    repo.licenceToken = null;
    await notifier().refresh();
    final calls = repo.meCalls;
    final hold = repo.hold = Completer<void>();
    now = DateTime.utc(2027, 2, 2);
    final done = notifier().reevaluate();
    await settle();

    expect(repo.meCalls, calls + 1);
    expect(LicenseMutationGate.instance.isLicensed, isTrue);
    expect(offlineState(), const LicenceFull());

    hold.complete();
    await done;
    expect(LicenseMutationGate.instance.isLicensed, isTrue);
  });

  test('a server reply without plan details still lifts offline read-only',
      () async {
    await goOnlineAt(t);
    repo.offline = true;
    now = t.add(const Duration(days: 18));
    await notifier().refresh();
    expect(LicenseMutationGate.instance.isLicensed, isFalse);

    now = t.add(const Duration(days: 18, minutes: 5));
    repo
      ..offline = false
      ..entitlements = null
      ..licenceToken = null;
    await notifier().refresh();

    expect(offlineState(), const LicenceFull());
    expect(LicenseMutationGate.instance.isLicensed, isTrue);
    expect(LicenseMutationGate.instance.offlineReadOnlyReason, isNull);
  });

  test('reconnect lifts read-only', () async {
    await goOnlineAt(t);
    repo.offline = true;
    now = t.add(const Duration(days: 18));
    await notifier().refresh();
    expect(LicenseMutationGate.instance.isLicensed, isFalse);

    await goOnlineAt(t.add(const Duration(days: 18, minutes: 5)));
    expect(offlineState(), const LicenceFull());
    expect(LicenseMutationGate.instance.isLicensed, isTrue);
    expect(LicenseMutationGate.instance.offlineReadOnlyReason, isNull);
  });

  test(
    'restoreFromDevice applies the stored licence with no network call',
    () async {
      await goOnlineAt(t);
      final calls = repo.meCalls;
      LicenseMutationGate.instance.setLicensed(false);
      now = t.add(const Duration(days: 1));
      await notifier().restoreFromDevice(accountId: 'acc-1');
      expect(repo.meCalls, calls);
      expect(LicenseMutationGate.instance.isLicensed, isTrue);
      expect(offlineState(), const LicenceFull());
    },
  );

  test('reconnect with an expired access token renews it and lifts read-only',
      () async {
    await goOnlineAt(t);
    repo.offline = true;
    now = t.add(const Duration(days: 18));
    await notifier().refresh();
    expect(LicenseMutationGate.instance.isLicensed, isFalse);

    // Back online, but the in-memory access token has long expired.
    now = t.add(const Duration(days: 18, minutes: 5));
    final fresh = '${_accessToken('acc-1')}x';
    repo
      ..offline = false
      ..rejected.add(_accessToken('acc-1'))
      ..licenceToken = await tokenAt(now);
    renewedToken = fresh;
    await notifier().refresh();

    expect(renewCalls, 1);
    expect(offlineState(), const LicenceFull());
    expect(LicenseMutationGate.instance.isLicensed, isTrue);
  });

  test('server error while online keeps the confirmed licence', () async {
    // Licensed online, but no signed token yet (e.g. first run after update).
    repo.licenceToken = null;
    await notifier().refresh();
    repo.serverError = true;
    now = t.add(const Duration(minutes: 1));
    await notifier().refresh();
    expect(LicenseMutationGate.instance.isLicensed, isTrue);
    expect(offlineState(), const LicenceFull());
  });

  test('connection lost while the app stays open: warns on day 15', () async {
    await goOnlineAt(t);
    repo.offline = true;
    notifier().connectivityLost();
    now = t.add(const Duration(days: 14, hours: 1));
    await notifier().reevaluate();
    expect(
      offlineState(),
      const LicenceWarning(daysOffline: 14, daysLeft: 3),
    );
  });

  test('online with a stale check asks the server again', () async {
    await goOnlineAt(t);
    final calls = repo.meCalls;
    now = t.add(const Duration(days: 15));
    await notifier().reevaluate();
    expect(repo.meCalls, greaterThan(calls));
  });
}
