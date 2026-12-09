import 'dart:async';
import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/auth/models/auth_session.dart';
import 'package:billing_baba/features/auth/models/auth_user.dart';
import 'package:billing_baba/features/auth/models/business_summary.dart';
import 'package:billing_baba/features/auth/repositories/auth_repository.dart';
import 'package:billing_baba/features/auth/services/auth_service.dart';
import 'package:billing_baba/features/business/data/business_cache.dart';
import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _jwt(Map<String, dynamic> claims) {
  String enc(Object value) {
    final raw = value is String ? value : jsonEncode(value);
    return base64Url.encode(utf8.encode(raw)).replaceAll('=', '');
  }

  return '${enc({'alg': 'none'})}.${enc(claims)}.sig';
}

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository() : super(dio: Dio());

  Object? meError;
  Object? refreshError;

  /// When set, `refresh` waits for it before answering.
  Completer<void>? refreshHold;

  @override
  Future<AuthSession> refresh({
    required String refreshToken,
    String? businessId,
  }) async {
    final hold = refreshHold;
    if (hold != null) await hold.future;
    final error = refreshError;
    if (error != null) throw error;
    throw StateError('refresh not configured');
  }

  @override
  Future<MeResponse> me(String accessToken) async {
    final error = meError;
    if (error != null) throw error;
    throw StateError('me not configured');
  }
}

class _MemoryStorage extends StorageService {
  _MemoryStorage() : super(preferences: null);

  final Map<String, String> _prefs = {};
  final Map<String, String> _secure = {};

  @override
  Future<void> init() async {}

  @override
  String? read(String key) => _prefs[key];

  @override
  Future<void> write(String key, String value) async {
    _prefs[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    _prefs.remove(key);
  }

  @override
  Future<String?> readSecure(String key) async => _secure[key];

  @override
  Future<void> writeSecure(String key, String value) async {
    _secure[key] = value;
  }

  @override
  Future<void> deleteSecure(String key) async {
    _secure.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => dotenv.loadFromString(envString: 'FILE_LOGGING=false'));

  late _MemoryStorage storage;
  late _FakeAuthRepository repository;
  late AuthService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = _MemoryStorage();
    repository = _FakeAuthRepository();
    service = AuthService(repository: repository, storage: storage);
  });

  test(
    'loadStoredSession offline uses JWT user_id/account_id not sub',
    () async {
      final token = _jwt({
        'exp': 2000000000,
        'account_id': 'acct-uuid',
        'user_id': 'user-uuid',
        'phone': '919876543210',
        'role': 'owner',
      });
      await storage.writeSecure(StorageKeys.accessToken, token);
      await storage.writeSecure(StorageKeys.refreshToken, 'refresh');
      await storage.write(StorageKeys.accountPhone, '919876543210');

      repository.meError = DioException(
        requestOptions: RequestOptions(path: '/auth/me'),
        type: DioExceptionType.connectionError,
      );

      final session = await service.loadStoredSession();

      expect(session, isNotNull);
      expect(session!.user.id, 'user-uuid');
      expect(session.user.id, isNot(equals('offline')));
      expect(session.user.phone, '919876543210');
      expect(session.user.role, 'owner');
      expect(session.businesses, isEmpty);
    },
  );

  test(
    'loadStoredSession offline falls back to account_id when unscoped',
    () async {
      final token = _jwt({
        'exp': 2000000000,
        'account_id': 'acct-uuid',
        'phone': '919876543210',
      });
      await storage.writeSecure(StorageKeys.accessToken, token);
      await storage.writeSecure(StorageKeys.refreshToken, 'refresh');

      repository.meError = DioException(
        requestOptions: RequestOptions(path: '/auth/me'),
        type: DioExceptionType.connectionError,
      );

      final session = await service.loadStoredSession();

      expect(session!.user.id, 'acct-uuid');
    },
  );

  test('seedBusinessListCache writes session businesses', () async {
    final token = _jwt({
      'exp': 2000000000,
      'account_id': 'acct-uuid',
    });
    final session = AuthSession(
      accessToken: token,
      refreshToken: 'refresh',
      expiresIn: 0,
      user: const AuthUser(id: 'acct-uuid', phone: '91'),
      businesses: const [
        BusinessSummary(id: 'biz-1', name: 'Acme', role: 'owner'),
      ],
    );

    await service.seedBusinessListCache(session);

    final cache = BusinessCache(storage);
    final cached = await cache.readBusinesses();
    expect(cached, hasLength(1));
    expect(cached.first['id'], 'biz-1');
    expect(cache.readCachedBusinessesAccountId(), 'acct-uuid');
  });

  group('expired access token (offline cold start)', () {
    late String expired;

    setUp(() async {
      expired = _jwt({
        'exp': 1000000000, // 2001: long expired
        'account_id': 'acct-uuid',
        'user_id': 'user-uuid',
        'phone': '919876543210',
        'role': 'owner',
      });
      await storage.writeSecure(StorageKeys.accessToken, expired);
      await storage.writeSecure(StorageKeys.refreshToken, 'refresh');
    });

    DioException httpError(int status) => DioException(
      requestOptions: RequestOptions(path: '/auth/refresh'),
      response: Response(
        requestOptions: RequestOptions(path: '/auth/refresh'),
        statusCode: status,
      ),
      type: DioExceptionType.badResponse,
    );

    test('no network keeps the session and the stored tokens', () async {
      repository.refreshError = DioException(
        requestOptions: RequestOptions(path: '/auth/refresh'),
        type: DioExceptionType.connectionError,
      );

      final session = await service.loadStoredSession();

      expect(session, isNotNull);
      expect(session!.accessToken, expired);
      expect(session.refreshToken, 'refresh');
      expect(session.user.id, 'user-uuid');
      expect(session.user.role, 'owner');
      expect(await storage.readSecure(StorageKeys.accessToken), expired);
      expect(await storage.readSecure(StorageKeys.refreshToken), 'refresh');
    });

    test(
      'other callers still get null offline (switch company, retry)',
      () async {
        repository.refreshError = DioException(
          requestOptions: RequestOptions(path: '/auth/refresh'),
          type: DioExceptionType.connectionError,
        );

        final session = await service.refreshStoredSession();

        expect(session, isNull);
        expect(await storage.readSecure(StorageKeys.refreshToken), 'refresh');
      },
    );

    for (final startUpFirst in [false, true]) {
      test(
        'concurrent renewals offline: only start-up gets the offline session '
        '(start-up ${startUpFirst ? 'first' : 'second'})',
        () async {
          repository
            ..refreshError = DioException(
              requestOptions: RequestOptions(path: '/auth/refresh'),
              type: DioExceptionType.connectionError,
            )
            ..refreshHold = Completer<void>();

          late Future<AuthSession?> startUp;
          late Future<AuthSession?> other;
          if (startUpFirst) {
            startUp = service.refreshStoredSession(keepSessionWhenOffline: true);
            other = service.refreshStoredSession();
          } else {
            other = service.refreshStoredSession();
            startUp = service.refreshStoredSession(keepSessionWhenOffline: true);
          }
          repository.refreshHold!.complete();

          expect(await other, isNull);
          final session = await startUp;
          expect(session, isNotNull);
          expect(session!.accessToken, expired);
        },
      );
    }

    test('401 from refresh signs out', () async {
      repository.refreshError = httpError(401);

      final session = await service.loadStoredSession();

      expect(session, isNull);
      expect(await storage.readSecure(StorageKeys.refreshToken), isNull);
    });

    test('500 from refresh keeps the tokens (unchanged)', () async {
      repository.refreshError = httpError(500);

      final session = await service.loadStoredSession();

      expect(session, isNull);
      expect(await storage.readSecure(StorageKeys.refreshToken), 'refresh');
    });
  });

  test('offlineSessionFromStoredTokens builds the offline session', () {
    final token = _jwt({
      'exp': 1000000000,
      'account_id': 'acct-uuid',
      'user_id': 'user-uuid',
      'phone': '919876543210',
      'role': 'owner',
    });
    final session = service.offlineSessionFromStoredTokens(
      accessToken: token,
      refreshToken: 'refresh',
    );
    expect(session.accessToken, token);
    expect(session.user.id, 'user-uuid');
    expect(session.user.phone, '919876543210');
  });
}
