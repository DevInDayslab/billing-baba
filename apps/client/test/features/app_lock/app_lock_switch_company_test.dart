import 'package:billing_baba/core/routing/app_router.dart';
import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_providers.dart';
import 'package:billing_baba/features/app_lock/application/device_passcode_provider.dart';
import 'package:billing_baba/features/app_lock/data/app_lock_repository.dart';
import 'package:billing_baba/features/app_lock/domain/app_lock_state.dart';
import 'package:billing_baba/features/app_lock/domain/device_passcode_settings.dart';
import 'package:billing_baba/features/app_lock/presentation/app_lock_overlay.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/auth/models/auth_session.dart';
import 'package:billing_baba/features/auth/models/auth_user.dart';
import 'package:billing_baba/features/auth/models/business_summary.dart';
import 'package:billing_baba/features/collaboration/application/company_directory_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _MemoryStorage extends StorageService {
  final secure = <String, String>{};

  @override
  Future<void> init() async {}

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

class _CurrentCompany extends Notifier<String> {
  @override
  String build() => 'locked-a';

  void open(String id) => state = id;
}

final _currentCompany = NotifierProvider<_CurrentCompany, String>(
  _CurrentCompany.new,
);

const _owner = [BusinessSummary(id: 'locked-a', name: 'A', role: 'owner')];
const _staffOnly = [BusinessSummary(id: 'locked-a', name: 'A', role: 'biller')];

class _FakeAuth extends Auth {
  _FakeAuth({required this.businesses, required this.isOnline});

  final List<BusinessSummary> businesses;
  final bool isOnline;

  @override
  AuthState build() => AuthState(
    status: AuthStatus.authenticated,
    session: AuthSession(
      accessToken: 'a',
      refreshToken: 'r',
      expiresIn: 60,
      user: const AuthUser(id: 'u', phone: '919876543210'),
      businesses: businesses,
    ),
  );

  @override
  Future<void> enterBusinessSelection() async {
    // Offline, the real notifier stays on the current company.
    if (!isOnline) return;
    state = state.copyWith(status: AuthStatus.needsBusinessSelection);
  }

  void reopen() => state = state.copyWith(status: AuthStatus.authenticated);
}

/// `locked-a` and `locked-b` have app lock on; `open-c` has none.
Future<ProviderContainer> _pumpApp(
  WidgetTester tester, {
  List<BusinessSummary> businesses = _owner,
  bool isOnline = true,
}) async {
  final storage = _MemoryStorage();
  for (final (id, pin) in [('locked-a', '1111'), ('locked-b', '2222')]) {
    final repo = AppLockRepository(storage, id);
    await repo.savePin(pin);
    await repo.saveSettings(const DevicePasscodeSettings(appLock: true));
  }
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('dashboard')),
      ),
      GoRoute(
        path: AppRoutes.businessList,
        builder: (_, _) => const Scaffold(body: Text('company list')),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith(
          () => _FakeAuth(businesses: businesses, isOnline: isOnline),
        ),
        appRouterProvider.overrideWithValue(router),
        companyDirectoryProvider.overrideWith((ref) async => []),
        appLockRepositoryProvider.overrideWith(
          (ref) async =>
              AppLockRepository(storage, ref.watch(_currentCompany)),
        ),
        legacyPasscodeSettingsProvider.overrideWithValue(
          () async => DevicePasscodeSettings.off,
        ),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => Stack(
          fit: StackFit.expand,
          children: [
            AppLockFocusGuard(child: child!),
            const AppLockOverlay(),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
}

Future<void> _open(
  WidgetTester tester,
  ProviderContainer container,
  String id,
) async {
  container.read(_currentCompany.notifier).open(id);
  await tester.pumpAndSettle();
}

Future<void> _unlock(WidgetTester tester, String pin) async {
  await tester.enterText(find.byType(TextField), pin);
  await tester.tap(find.text('Unlock'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => dotenv.loadFromString(envString: 'FILE_LOGGING=false'));

  testWidgets('Switch Company leaves the locked company for the list', (
    tester,
  ) async {
    final container = await _pumpApp(tester);

    await tester.tap(find.text('Switch Company'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Enter passcode'), findsNothing);
    expect(find.text('company list'), findsOneWidget);

    // Opening the same company again asks for the passcode again.
    (container.read(authProvider.notifier) as _FakeAuth).reopen();
    await tester.pumpAndSettle();
    expect(find.text('Enter passcode'), findsOneWidget);
  });

  testWidgets('a failed switch keeps the company locked', (tester) async {
    await _pumpApp(tester, isOnline: false);

    await tester.tap(find.text('Switch Company'));
    await tester.pumpAndSettle();

    expect(find.text('Enter passcode'), findsOneWidget);
    expect(find.textContaining('Could not switch company'), findsOneWidget);
    expect(find.text('company list'), findsNothing);
  });

  testWidgets('hidden for a user who belongs to one company only', (
    tester,
  ) async {
    await _pumpApp(tester, businesses: _staffOnly);

    expect(find.text('Enter passcode'), findsOneWidget);
    expect(find.text('Switch Company'), findsNothing);
  });

  testWidgets('unlocking one company does not unlock another', (tester) async {
    final container = await _pumpApp(tester);
    await _unlock(tester, '1111');
    expect(find.text('Enter passcode'), findsNothing);

    await _open(tester, container, 'locked-b');

    expect(find.text('Enter passcode'), findsOneWidget);
    await _unlock(tester, '1111');
    expect(find.text('Incorrect passcode'), findsOneWidget);
    await _unlock(tester, '2222');
    expect(find.text('Enter passcode'), findsNothing);
  });

  testWidgets('a company without a passcode opens freely', (tester) async {
    final container = await _pumpApp(tester);

    await _open(tester, container, 'open-c');

    expect(find.text('Enter passcode'), findsNothing);
    expect(find.text('dashboard'), findsOneWidget);
  });

  testWidgets('the gate holds while the company is briefly unknown', (
    tester,
  ) async {
    final container = await _pumpApp(tester);

    await _open(tester, container, '');
    expect(container.read(appLockProvider).status, AppLockStatus.locked);

    await _open(tester, container, 'locked-a');
    await _unlock(tester, '1111');
    await _open(tester, container, '');
    await _open(tester, container, 'locked-a');
    expect(container.read(appLockProvider).status, AppLockStatus.unlocked);
  });
}
