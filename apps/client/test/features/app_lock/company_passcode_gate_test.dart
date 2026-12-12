import 'dart:async';
import 'dart:convert';

import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_providers.dart';
import 'package:billing_baba/features/app_lock/application/device_passcode_provider.dart';
import 'package:billing_baba/features/app_lock/data/app_lock_repository.dart';
import 'package:billing_baba/features/app_lock/domain/app_lock_state.dart';
import 'package:billing_baba/features/app_lock/domain/device_passcode_settings.dart';
import 'package:billing_baba/features/app_lock/presentation/app_lock_overlay.dart';
import 'package:billing_baba/features/app_lock/presentation/company_passcode_gate.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/auth/models/auth_session.dart';
import 'package:billing_baba/features/auth/models/auth_user.dart';
import 'package:billing_baba/features/business/models/business_model.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/transaction_firm_dropdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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

String _token(String? businessId) {
  String part(Map<String, Object?> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return '${part({'alg': 'none'})}.'
      '${part({'business_id': businessId, 'role': 'owner'})}.x';
}

AuthState _state(String? businessId) => AuthState(
  status: businessId == null
      ? AuthStatus.needsBusinessSelection
      : AuthStatus.authenticated,
  session: AuthSession(
    accessToken: _token(businessId),
    refreshToken: 'r',
    expiresIn: 60,
    user: const AuthUser(id: 'u', phone: '919876543210'),
    businesses: const [],
  ),
);

/// Starts on the company list.
class _FakeAuth extends Auth {
  _FakeAuth({required this.isOnline});

  final bool isOnline;

  @override
  AuthState build() => _state(null);

  @override
  Future<void> selectBusiness(String businessId) async {
    state = _state(businessId);
  }

  @override
  Future<void> enterBusinessSelection() async {
    // Offline, the real notifier stays on the current company.
    if (isOnline) state = _state(null);
  }
}

/// `locked` has app lock on (PIN 1111); `open` has none.
Future<ProviderContainer> _pumpApp(
  WidgetTester tester, {
  bool isOnline = true,
  Widget home = const Scaffold(body: Text('company list')),
}) async {
  final storage = _MemoryStorage();
  final repo = AppLockRepository(storage, 'locked');
  await repo.savePin('1111');
  await repo.saveSettings(const DevicePasscodeSettings(appLock: true));

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith(() => _FakeAuth(isOnline: isOnline)),
        storageServiceProvider.overrideWith((ref) async => storage),
        appLockRepositoryProvider.overrideWith(
          (ref) async => AppLockRepository(
            storage,
            ref.watch(authProvider.select(sessionBusinessId)) ?? '',
          ),
        ),
        legacyPasscodeSettingsProvider.overrideWithValue(
          (_) async => DevicePasscodeSettings.off,
        ),
      ],
      child: MaterialApp(
        builder: (context, child) => Stack(
          fit: StackFit.expand,
          children: [
            AppLockFocusGuard(child: child!),
            const AppLockOverlay(),
          ],
        ),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
}

/// Runs a company-list action that scopes the session, as the real ones do.
class _Action {
  _Action(this.tester, this.container, this.businessId) {
    result = runProtectedCompanyAction<String>(
      tester.element(find.text('company list')),
      businessId: businessId,
      action: () async {
        runs++;
        await container.read(authProvider.notifier).selectBusiness(businessId);
        await finish.future;
        return 'done';
      },
    );
  }

  final WidgetTester tester;
  final ProviderContainer container;
  final String businessId;
  final finish = Completer<void>();
  late final Future<String?> result;
  var runs = 0;
}

Future<void> _enterPin(WidgetTester tester, String pin) async {
  await tester.enterText(find.byType(TextField), pin);
  await tester.tap(find.text('Continue'));
  await tester.pumpAndSettle();
}

AuthStatus _authStatus(ProviderContainer container) =>
    container.read(authProvider).status;

void main() {
  setUpAll(() => dotenv.loadFromString(envString: 'FILE_LOGGING=false'));

  testWidgets('cancelling the passcode runs nothing', (tester) async {
    final container = await _pumpApp(tester);
    final action = _Action(tester, container, 'locked');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(await action.result, isNull);
    expect(action.runs, 0);
    expect(_authStatus(container), AuthStatus.needsBusinessSelection);
  });

  testWidgets('a wrong passcode runs nothing', (tester) async {
    final container = await _pumpApp(tester);
    final action = _Action(tester, container, 'locked');
    await tester.pumpAndSettle();

    await _enterPin(tester, '9999');

    expect(find.textContaining('Incorrect passcode'), findsOneWidget);
    expect(find.text('Forgot PIN?'), findsNothing);
    expect(action.runs, 0);
    expect(_authStatus(container), AuthStatus.needsBusinessSelection);
  });

  testWidgets('the right passcode runs the action, then leaves the company', (
    tester,
  ) async {
    final container = await _pumpApp(tester);
    final action = _Action(tester, container, 'locked');
    await tester.pumpAndSettle();

    await _enterPin(tester, '1111');

    expect(action.runs, 1);
    // No lock screen on top of the action the passcode was just entered for.
    expect(container.read(appLockProvider).status, AppLockStatus.unlocked);

    action.finish.complete();
    await tester.pumpAndSettle();

    expect(await action.result, 'done');
    expect(_authStatus(container), AuthStatus.needsBusinessSelection);

    // The next action asks again.
    _Action(tester, container, 'locked');
    await tester.pumpAndSettle();
    expect(find.text('Enter passcode'), findsOneWidget);
  });

  testWidgets('a company without a passcode is not asked for one', (
    tester,
  ) async {
    final container = await _pumpApp(tester);
    final action = _Action(tester, container, 'open');
    await tester.pumpAndSettle();

    expect(find.text('Enter passcode'), findsNothing);
    expect(action.runs, 1);
    action.finish.complete();
    await tester.pumpAndSettle();
    expect(_authStatus(container), AuthStatus.needsBusinessSelection);
  });

  testWidgets('stays locked when the company cannot be left', (tester) async {
    final container = await _pumpApp(tester, isOnline: false);
    final action = _Action(tester, container, 'locked');
    await tester.pumpAndSettle();
    await _enterPin(tester, '1111');

    action.finish.complete();
    await tester.pumpAndSettle();

    expect(container.read(appLockProvider).status, AppLockStatus.locked);
    expect(find.text('Enter passcode'), findsOneWidget);
  });

  testWidgets('opening a company during an action asks for the passcode', (
    tester,
  ) async {
    final container = await _pumpApp(tester);
    final action = _Action(tester, container, 'locked');
    await tester.pumpAndSettle();
    await _enterPin(tester, '1111');

    container.read(appLockProvider.notifier).cancelTemporaryAccess();
    await tester.pumpAndSettle();
    expect(container.read(appLockProvider).status, AppLockStatus.locked);

    // The finished action must not pull the user out of the opened company.
    action.finish.complete();
    await tester.pumpAndSettle();
    expect(_authStatus(container), AuthStatus.authenticated);
  });

  testWidgets('entering a company covers the app before any other frame', (
    tester,
  ) async {
    final container = await _pumpApp(tester);

    unawaited(container.read(authProvider.notifier).selectBusiness('locked'));

    // Already gated, with no frame or await in between.
    expect(container.read(appLockProvider).isGating, isTrue);
    await tester.pumpAndSettle();
    expect(container.read(appLockProvider).status, AppLockStatus.locked);
  });

  group('firm dropdown', () {
    Future<List<String>> pickFirm(WidgetTester tester, String name) async {
      final picked = <String>[];
      await _pumpApp(
        tester,
        home: Scaffold(
          body: TransactionFirmDropdown(
            businesses: const [
              BusinessModel(
                id: 'open',
                name: 'Open Store',
                syncStatus: SyncStatus.off,
              ),
              BusinessModel(
                id: 'locked',
                name: 'Locked Store',
                syncStatus: SyncStatus.off,
              ),
            ],
            selectedFirmId: name == 'Open Store' ? 'locked' : 'open',
            fallbackName: '',
            decoration: const InputDecoration(),
            onSelected: picked.add,
          ),
        ),
      );
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
      return picked;
    }

    testWidgets('a locked firm is selected only with its passcode', (
      tester,
    ) async {
      final picked = await pickFirm(tester, 'Locked Store');
      expect(find.text('Enter the passcode of Locked Store.'), findsOneWidget);
      expect(picked, isEmpty);

      await _enterPin(tester, '1111');

      expect(picked, ['locked']);
    });

    testWidgets('cancelling keeps the previous firm', (tester) async {
      final picked = await pickFirm(tester, 'Locked Store');

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(picked, isEmpty);
      expect(
        tester
            .widget<DropdownButton<String>>(
              find.byType(DropdownButton<String>),
            )
            .value,
        'open',
      );
    });

    testWidgets('a firm without a passcode is selected at once', (
      tester,
    ) async {
      final picked = await pickFirm(tester, 'Open Store');

      expect(find.text('Enter passcode'), findsNothing);
      expect(picked, ['open']);
    });
  });

  testWidgets('switching to a verified company does not ask twice', (
    tester,
  ) async {
    final container = await _pumpApp(tester);

    await openVerifiedCompany(
      container,
      businessId: 'locked',
      passcode: CompanyPasscodeResult.verified,
    );
    await tester.pumpAndSettle();

    expect(_authStatus(container), AuthStatus.authenticated);
    expect(container.read(appLockProvider).status, AppLockStatus.unlocked);
    expect(find.text('Enter passcode'), findsNothing);
  });
}
