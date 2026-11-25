import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/auth/models/otp_phase.dart';
import 'package:billing_baba/features/auth/repositories/auth_repository.dart';
import 'package:billing_baba/features/auth/services/auth_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Signed-out storage: no tokens at all.
class _EmptyStorage extends StorageService {
  _EmptyStorage() : super(preferences: null);

  @override
  Future<void> init() async {}

  @override
  String? read(String key) => null;

  @override
  Future<void> write(String key, String value) async {}

  @override
  Future<void> remove(String key) async {}

  @override
  Future<String?> readSecure(String key) async => null;

  @override
  Future<void> writeSecure(String key, String value) async {}

  @override
  Future<void> deleteSecure(String key) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => dotenv.loadFromString(envString: 'FILE_LOGGING=false'));

  test('a late token refresh does not abort OTP sign-in', () async {
    final storage = _EmptyStorage();
    final container = ProviderContainer(
      overrides: [
        storageServiceProvider.overrideWith((ref) async => storage),
        authServiceProvider.overrideWith(
          (ref) async => AuthService(
            repository: AuthRepository(dio: Dio()),
            storage: storage,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    // Let the startup session restore settle on the signed-out state.
    final signedOut = Future.doWhile(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return container.read(authProvider).status != AuthStatus.unauthenticated;
    });
    await signedOut.timeout(const Duration(seconds: 20));

    final notifier = container.read(authProvider.notifier);
    const awaitingOtp = AuthState(
      status: AuthStatus.otpSent,
      otpPhase: OtpPhase.otpSent,
      reqId: 'request-1',
      phone: '9876543210',
    );
    notifier.state = awaitingOtp;

    // What the auth interceptor does when a request returns 401.
    expect(await notifier.refreshAccessToken(), isNull);

    final after = container.read(authProvider);
    expect(after.status, AuthStatus.otpSent);
    expect(after.reqId, 'request-1');
  });
}
