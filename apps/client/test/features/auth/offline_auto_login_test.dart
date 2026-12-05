import 'dart:async';
import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/auth/models/auth_session.dart';
import 'package:billing_baba/features/auth/models/auth_user.dart';
import 'package:billing_baba/features/auth/repositories/auth_repository.dart';
import 'package:billing_baba/features/auth/services/auth_service.dart';
import 'package:billing_baba/features/licensing/application/account_entitlements_provider.dart';
import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';
import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

String _jwt(Map<String, dynamic> claims) {
  String enc(Object v) =>
      base64Url.encode(utf8.encode(jsonEncode(v))).replaceAll('=', '');
  return '${enc({'alg': 'none'})}.${enc(claims)}.sig';
}

final String _token = _jwt({
  'exp': 1000000000,
  'account_id': 'acc-1',
  'user_id': 'user-1',
  'phone': '919876543210',
});

class _MemoryStorage extends StorageService {
  _MemoryStorage() : super(preferences: null);

  final local = <String, String>{};
  final secure = <String, String>{};

  @override
  Future<void> init() async {}

  @override
  String? read(String key) => local[key];

  @override
  Future<void> write(String key, String value) async {
    local[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    local.remove(key);
  }

  @override
  Future<String?> readSecure(String key) async => secure[key];

  @override
  Future<void> writeSecure(String key, String value) async {
    secure[key] = value;
  }

  @override
  Future<void> deleteSecure(String key) async {
    secure.remove(key);
  }
}

class _RestoredSessionService extends AuthService {
  _RestoredSessionService(StorageService storage)
    : super(
        repository: AuthRepository(dio: Dio()),
        storage: storage,
      );

  @override
  Future<AuthSession?> loadStoredSession() async => AuthSession(
    accessToken: _token,
    refreshToken: 'refresh',
    expiresIn: 0,
    user: const AuthUser(id: 'user-1', phone: '919876543210'),
    businesses: const [],
  );
}

/// Stored-session restore that never finishes in time (slow / no network).
class _SlowSessionService extends AuthService {
  _SlowSessionService(StorageService storage)
    : super(
        repository: AuthRepository(dio: Dio()),
        storage: storage,
      );

  @override
  Future<AuthSession?> loadStoredSession() async =>
      throw TimeoutException('offline');
}

/// Stored-session restore that answers only when the test says so.
class _LateSessionService extends AuthService {
  _LateSessionService(StorageService storage)
    : super(
        repository: AuthRepository(dio: Dio()),
        storage: storage,
      );

  final answer = Completer<AuthSession?>();

  @override
  Future<AuthSession?> loadStoredSession() => answer.future;
}

class _RecordingEntitlements extends AccountEntitlementsNotifier {
  _RecordingEntitlements(this.log);

  final List<String> log;

  @override
  Future<void> restoreFromDevice({required String accountId}) async {
    log.add('restore:$accountId');
  }

  @override
  Future<AccountEntitlements> refresh() async {
    log.add('refresh');
    return AccountEntitlements.unlicensed;
  }
}

Future<AuthStatus> _settledStatus(ProviderContainer container) async {
  await Future.doWhile(() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return container.read(authProvider).status == AuthStatus.initializing;
  }).timeout(const Duration(seconds: 20));
  return container.read(authProvider).status;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => dotenv.loadFromString(envString: 'FILE_LOGGING=false'));

  test('stored licence is applied before the server check', () async {
    final storage = _MemoryStorage();
    final log = <String>[];
    final container = ProviderContainer(
      overrides: [
        storageServiceProvider.overrideWith((ref) async => storage),
        authServiceProvider.overrideWith(
          (ref) async => _RestoredSessionService(storage),
        ),
        accountEntitlementsProvider.overrideWith(
          () => _RecordingEntitlements(log),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(authProvider);

    await _settledStatus(container);

    expect(log, isNotEmpty);
    expect(log.first, 'restore:acc-1');
    expect(log, contains('refresh'));
  });

  test('slow network at start-up keeps the stored session', () async {
    final storage = _MemoryStorage()
      ..secure[StorageKeys.accessToken] = _token
      ..secure[StorageKeys.refreshToken] = 'refresh';
    final log = <String>[];
    final container = ProviderContainer(
      overrides: [
        storageServiceProvider.overrideWith((ref) async => storage),
        authServiceProvider.overrideWith(
          (ref) async => _SlowSessionService(storage),
        ),
        accountEntitlementsProvider.overrideWith(
          () => _RecordingEntitlements(log),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(authProvider);

    final status = await _settledStatus(container);

    expect(status, isNot(AuthStatus.unauthenticated));
    expect(container.read(authProvider).session?.accessToken, _token);
    expect(log.first, 'restore:acc-1');
  });

  test('slow network with no stored tokens signs out as before', () async {
    final storage = _MemoryStorage();
    final container = ProviderContainer(
      overrides: [
        storageServiceProvider.overrideWith((ref) async => storage),
        authServiceProvider.overrideWith(
          (ref) async => _SlowSessionService(storage),
        ),
        accountEntitlementsProvider.overrideWith(
          () => _RecordingEntitlements(<String>[]),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(authProvider);

    expect(await _settledStatus(container), AuthStatus.unauthenticated);
  });

  group('restore that finishes after the start-up timeout', () {
    final renewed = _jwt({
      'exp': 2000000000,
      'account_id': 'acc-1',
      'user_id': 'user-1',
      'phone': '919876543210',
    });
    late _MemoryStorage storage;
    late _LateSessionService service;
    late ProviderContainer container;

    setUp(() async {
      sessionRestoreTimeout = const Duration(milliseconds: 50);
      addTearDown(() => sessionRestoreTimeout = const Duration(seconds: 8));
      storage = _MemoryStorage()
        ..secure[StorageKeys.accessToken] = _token
        ..secure[StorageKeys.refreshToken] = 'refresh';
      service = _LateSessionService(storage);
      container = ProviderContainer(
        overrides: [
          storageServiceProvider.overrideWith((ref) async => storage),
          authServiceProvider.overrideWith((ref) async => service),
          accountEntitlementsProvider.overrideWith(
            () => _RecordingEntitlements(<String>[]),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.read(authProvider);
      await _settledStatus(container);
      expect(container.read(authProvider).session?.accessToken, _token);
    });

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 100));

    test('renewed tokens replace the stored ones in memory', () async {
      storage
        ..secure[StorageKeys.accessToken] = renewed
        ..secure[StorageKeys.refreshToken] = 'refresh-2';
      service.answer.complete(
        AuthSession(
          accessToken: renewed,
          refreshToken: 'refresh-2',
          expiresIn: 0,
          user: const AuthUser(id: 'user-1', phone: '919876543210'),
          businesses: const [],
        ),
      );
      await settle();

      final session = container.read(authProvider).session;
      expect(session?.accessToken, renewed);
      expect(session?.refreshToken, 'refresh-2');
      expect(
        container.read(authProvider).status,
        isNot(AuthStatus.unauthenticated),
      );
    });

    test('a login the server removed signs out', () async {
      storage.secure
        ..remove(StorageKeys.accessToken)
        ..remove(StorageKeys.refreshToken);
      service.answer.complete(null);
      await settle();

      expect(container.read(authProvider).status, AuthStatus.unauthenticated);
      expect(container.read(authProvider).session, isNull);
    });

    test('no answer change when the restore fails offline', () async {
      service.answer.complete(null);
      await settle();

      expect(container.read(authProvider).session?.accessToken, _token);
      expect(
        container.read(authProvider).status,
        isNot(AuthStatus.unauthenticated),
      );
    });
  });
}
