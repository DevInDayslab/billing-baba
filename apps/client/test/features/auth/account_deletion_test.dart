import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/auth/models/auth_session.dart';
import 'package:billing_baba/features/auth/models/auth_user.dart';
import 'package:billing_baba/features/auth/repositories/auth_repository.dart';
import 'package:billing_baba/features/auth/services/auth_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRepo extends AuthRepository {
  _FakeRepo() : super(dio: Dio());

  Object? reviewError;
  Object? meError;
  Object? refreshError;
  final cancelledWith = <String>[];

  @override
  Future<void> cancelAccountDeletion({required String accessToken}) async {
    cancelledWith.add(accessToken);
  }

  @override
  Future<MeResponse> me(String accessToken) async {
    throw meError ?? StateError('unused');
  }

  @override
  Future<AuthSession> refresh({
    required String refreshToken,
    String? businessId,
  }) async {
    throw refreshError ?? StateError('unused');
  }

  @override
  Future<AuthSession> reviewLogin({
    required String phone,
    required String otp,
  }) async {
    throw reviewError ?? StateError('unused');
  }
}

class _MemoryStorage extends StorageService {
  _MemoryStorage() : super(preferences: null);

  final Map<String, String> prefs = {};
  final Map<String, String> secure = {};

  @override
  Future<void> init() async {}

  @override
  String? read(String key) => prefs[key];

  @override
  Future<void> write(String key, String value) async => prefs[key] = value;

  @override
  Future<void> remove(String key) async => prefs.remove(key);

  @override
  Future<String?> readSecure(String key) async => secure[key];

  @override
  Future<void> writeSecure(String key, String value) async =>
      secure[key] = value;

  @override
  Future<void> deleteSecure(String key) async => secure.remove(key);
}

DioException _apiError(int status, String code) => DioException(
  requestOptions: RequestOptions(path: '/x'),
  response: Response<Map<String, dynamic>>(
    requestOptions: RequestOptions(path: '/x'),
    statusCode: status,
    data: {
      'error': {'code': code, 'message': code},
    },
  ),
  type: DioExceptionType.badResponse,
);

DioException _http(int status) => DioException(
  requestOptions: RequestOptions(path: '/x'),
  response: Response<void>(
    requestOptions: RequestOptions(path: '/x'),
    statusCode: status,
  ),
  type: DioExceptionType.badResponse,
);

AuthSession _pendingDeletionSession() => AuthSession.fromJson({
  'access_token': 'new-access',
  'refresh_token': 'new-refresh',
  'expires_in': 900,
  'user': const AuthUser(id: 'acc', phone: '919876543210').toJson(),
  'businesses': const <Object>[],
  'account_deletion': {
    'scheduled_deletion_at': '2026-12-18T10:00:00.000Z',
    'grace_days': 7,
  },
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => dotenv.loadFromString(envString: 'FILE_LOGGING=false'));

  late _MemoryStorage storage;
  late _FakeRepo repo;
  late AuthService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = _MemoryStorage();
    repo = _FakeRepo();
    service = AuthService(repository: repo, storage: storage);
    await storage.writeSecure(StorageKeys.accessToken, 'real-access');
    await storage.writeSecure(StorageKeys.refreshToken, 'real-refresh');
    await storage.write(StorageKeys.accountPhone, '919876543210');
  });

  test(
    'account deleted on the server: credentials cleared and wipe flagged',
    () async {
      await storage.writeSecure(StorageKeys.deviceTrustToken, 'trust');

      await service.markAccountDeletedElsewhere();

      expect(storage.secure[StorageKeys.accessToken], isNull);
      expect(storage.secure[StorageKeys.refreshToken], isNull);
      expect(storage.secure[StorageKeys.deviceTrustToken], isNull);
      expect(storage.prefs[StorageKeys.accountPhone] ?? '', isEmpty);
      expect(service.hasAccountDeletedNotice, isTrue);

      await service.clearAccountDeletedNotice();
      expect(service.hasAccountDeletedNotice, isFalse);
    },
  );

  test(
    'app start: /auth/me says ACCOUNT_DELETED -> signed out, flagged',
    () async {
      repo.meError = _apiError(401, 'ACCOUNT_DELETED');

      expect(await service.loadStoredSession(), isNull);

      expect(storage.secure[StorageKeys.refreshToken], isNull);
      expect(service.hasAccountDeletedNotice, isTrue);
    },
  );

  test('refresh says ACCOUNT_DELETED -> signed out, flagged', () async {
    repo.refreshError = _apiError(401, 'ACCOUNT_DELETED');

    expect(await service.refreshStoredSession(), isNull);

    expect(storage.secure[StorageKeys.accessToken], isNull);
    expect(service.hasAccountDeletedNotice, isTrue);
  });

  test('ordinary expired session is not mistaken for deletion', () async {
    repo.refreshError = _apiError(401, 'INVALID_TOKEN');

    expect(await service.refreshStoredSession(), isNull);

    expect(storage.secure[StorageKeys.refreshToken], isNull);
    expect(service.hasAccountDeletedNotice, isFalse);
  });

  test(
    'review login returns null (not an error) for non-reviewer numbers',
    () async {
      repo.reviewError = _http(401);

      final session = await service.tryReviewLogin(
        phone: '919000000000',
        otp: '000000',
      );

      expect(session, isNull);
    },
  );

  test('review login reports rate limits and server errors', () async {
    for (final status in [429, 500]) {
      repo.reviewError = _http(status);

      await expectLater(
        service.tryReviewLogin(phone: '919000000000', otp: '000000'),
        throwsA(isA<DioException>()),
      );
    }
  });

  test(
    'refresh says ACCOUNT_DELETION_PENDING -> signed out, told once',
    () async {
      await storage.writeSecure(StorageKeys.deviceTrustToken, 'trust');
      repo.refreshError = _apiError(401, 'ACCOUNT_DELETION_PENDING');

      expect(await service.refreshStoredSession(), isNull);

      expect(storage.secure[StorageKeys.refreshToken], isNull);
      expect(storage.secure[StorageKeys.deviceTrustToken], isNull);
      expect(service.hasAccountDeletedNotice, isFalse);
      expect(service.takeAccountDeletionPendingNotice(), isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(service.takeAccountDeletionPendingNotice(), isFalse);
    },
  );

  test('a sign-in to an account awaiting deletion is not saved', () async {
    await service.clearSession();
    final session = _pendingDeletionSession();
    expect(session.isAccountDeletionPending, isTrue);

    await service.persistSession(session);

    expect(storage.secure[StorageKeys.accessToken], isNull);
    expect(storage.secure[StorageKeys.refreshToken], isNull);
  });

  test('cancelling the deletion at sign-in saves the session', () async {
    await service.clearSession();

    final active = await service.cancelPendingDeletion(
      _pendingDeletionSession(),
    );

    expect(repo.cancelledWith, ['new-access']);
    expect(active.isAccountDeletionPending, isFalse);
    expect(storage.secure[StorageKeys.accessToken], 'new-access');
    expect(storage.secure[StorageKeys.refreshToken], 'new-refresh');
  });
}
