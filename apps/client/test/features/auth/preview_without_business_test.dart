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

class _EmptyStorage extends StorageService {
  _EmptyStorage() : super(preferences: null);

  @override
  Future<void> init() async {}

  @override
  String? read(String key) => null;
}

/// A restored session for an account that has no company.
class _NoBusinessAuthService extends AuthService {
  _NoBusinessAuthService(StorageService storage)
    : super(
        repository: AuthRepository(dio: Dio()),
        storage: storage,
      );

  @override
  Future<AuthSession?> loadStoredSession() async => const AuthSession(
    accessToken: 'access',
    refreshToken: 'refresh',
    expiresIn: 900,
    user: AuthUser(id: 'account-b', phone: '919876543210'),
    businesses: [],
  );
}

class _Unlicensed extends AccountEntitlementsNotifier {
  @override
  Future<AccountEntitlements> refresh() async => AccountEntitlements.unlicensed;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => dotenv.loadFromString(envString: 'FILE_LOGGING=false'));

  test(
    'an unlicensed account without a company stays out of the app',
    () async {
      final storage = _EmptyStorage();
      final container = ProviderContainer(
        overrides: [
          storageServiceProvider.overrideWith((ref) async => storage),
          authServiceProvider.overrideWith(
            (ref) async => _NoBusinessAuthService(storage),
          ),
          accountEntitlementsProvider.overrideWith(_Unlicensed.new),
        ],
      );
      addTearDown(container.dispose);

      await Future.doWhile(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        final status = container.read(authProvider).status;
        return status == AuthStatus.initializing ||
            status == AuthStatus.unauthenticated;
      }).timeout(const Duration(seconds: 20));

      expect(
        container.read(authProvider).status,
        AuthStatus.needsBusinessSelection,
      );
    },
  );
}
