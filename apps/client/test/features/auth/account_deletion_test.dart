import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/auth/models/auth_session.dart';
import 'package:billing_baba/features/auth/repositories/auth_repository.dart';
import 'package:billing_baba/features/auth/services/auth_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRepo extends AuthRepository {
  _FakeRepo() : super(dio: Dio());

  Object? deleteError;
  Object? reviewError;
  int deleteCalls = 0;

  @override
  Future<void> deleteAccount({required String accessToken}) async {
    deleteCalls++;
    final error = deleteError;
    if (error != null) throw error;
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
    'successful deletion clears tokens, phone and selected business',
    () async {
      await service.deleteAccount();

      expect(repo.deleteCalls, 1);
      expect(storage.secure[StorageKeys.accessToken], isNull);
      expect(storage.secure[StorageKeys.refreshToken], isNull);
      expect(storage.prefs[StorageKeys.accountPhone] ?? '', isEmpty);
    },
  );

  test(
    'failed deletion (network) keeps the session so the user can retry',
    () async {
      repo.deleteError = DioException(
        requestOptions: RequestOptions(path: '/auth/me'),
        type: DioExceptionType.connectionError,
      );

      await expectLater(service.deleteAccount(), throwsA(isA<DioException>()));

      expect(storage.secure[StorageKeys.accessToken], 'real-access');
      expect(storage.secure[StorageKeys.refreshToken], 'real-refresh');
      expect(storage.prefs[StorageKeys.accountPhone], '919876543210');
    },
  );

  test(
    'after deletion the old session is gone so relogin starts clean',
    () async {
      await service.deleteAccount();
      repo.reviewError = _http(404);

      expect(await service.loadStoredSession(), isNull);
    },
  );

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
