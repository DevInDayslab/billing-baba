import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/auth/models/auth_session.dart';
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

  test('app start: /auth/me says ACCOUNT_DELETED -> signed out, flagged', () async {
    repo.meError = _apiError(401, 'ACCOUNT_DELETED');

    expect(await service.loadStoredSession(), isNull);

    expect(storage.secure[StorageKeys.refreshToken], isNull);
    expect(service.hasAccountDeletedNotice, isTrue);
  });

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
}
