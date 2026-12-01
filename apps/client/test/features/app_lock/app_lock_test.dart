import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_controller.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_providers.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_settings_actions.dart';
import 'package:billing_baba/features/app_lock/application/device_passcode_provider.dart';
import 'package:billing_baba/features/app_lock/data/app_lock_repository.dart';
import 'package:billing_baba/features/app_lock/domain/app_lock_state.dart';
import 'package:billing_baba/features/app_lock/domain/device_passcode_settings.dart';
import 'package:billing_baba/features/app_lock/presentation/app_lock_overlay.dart';
import 'package:billing_baba/features/app_lock/presentation/widgets/app_lock_pin_pad.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/auth/services/otp_service.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/business/models/business_profile_model.dart';
import 'package:billing_baba/shared/security/require_transaction_passcode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryStorage extends StorageService {
  final secure = <String, String>{};
  final local = <String, String>{};

  @override
  Future<void> init() async {}

  @override
  String? read(String key) => local[key];

  @override
  Future<void> write(String key, String value) async {
    local[key] = value;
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

class _FakeOtpService extends OtpService {
  final sentTo = <String>[];

  @override
  Future<String> sendOtp(String mobileNumber) async {
    sentTo.add(mobileNumber);
    return 'req-1';
  }

  @override
  Future<String> retryOtp(String reqId) async => reqId;

  @override
  Future<String> verifyOtp({
    required String reqId,
    required String otp,
  }) async {
    if (otp != '123456') {
      throw const OtpException('Invalid OTP. Please check and try again.');
    }
    return 'token';
  }
}

const _bothOn = DevicePasscodeSettings(appLock: true, editDelete: true);

/// A device that already has [pin] with the given switches.
Future<_MemoryStorage> _deviceWith(
  String pin,
  DevicePasscodeSettings settings,
) async {
  final storage = _MemoryStorage();
  final repo = AppLockRepository(storage, 'biz-1');
  await repo.savePin(pin);
  await repo.saveSettings(settings);
  return storage;
}

/// Mounts the lock gate exactly where the app does: beside the navigator.
Future<ProviderContainer> _pumpApp(
  WidgetTester tester, {
  required _MemoryStorage storage,
  required _FakeOtpService otp,
  Widget? home,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWithValue(
          const AuthState(status: AuthStatus.authenticated),
        ),
        appLockRepositoryProvider.overrideWith(
          (ref) async => AppLockRepository(storage, 'biz-1'),
        ),
        legacyPasscodeSettingsProvider.overrideWithValue(
          (_) async => DevicePasscodeSettings.off,
        ),
        appPasscodeOtpServiceProvider.overrideWithValue(otp),
        appPasscodeAccountPhoneProvider.overrideWithValue('919876543210'),
      ],
      child: MaterialApp(
        builder: (context, child) => Stack(
          fit: StackFit.expand,
          children: [
            AppLockFocusGuard(child: child!),
            const AppLockOverlay(),
          ],
        ),
        home: home ?? const Scaffold(body: Text('home')),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

Future<void> _verifyPhone(WidgetTester tester) async {
  await _tap(tester, 'Forgot PIN?');
  expect(find.textContaining('ending in 3210'), findsOneWidget);
  await _tap(tester, 'Send OTP');
  await tester.enterText(
    find.byKey(const ValueKey('passcode-reset-otp')),
    '123456',
  );
  await _tap(tester, 'Verify OTP');
}

void main() {
  group('device-only settings', () {
    test('a device without a PIN stays off whatever was synced', () async {
      final repo = AppLockRepository(_MemoryStorage(), 'biz-1');

      final settings = await repo.loadSettings(legacy: () async => _bothOn);

      expect(settings, DevicePasscodeSettings.off);
    });

    test('a device with a PIN takes the old switches only once', () async {
      final repo = AppLockRepository(_MemoryStorage(), 'biz-1');
      await repo.savePin('1111');

      final first = await repo.loadSettings(legacy: () async => _bothOn);
      final later = await repo.loadSettings(
        legacy: () async => DevicePasscodeSettings.off,
      );

      expect(first, _bothOn);
      expect(later, _bothOn);
    });

    test('an updated device keeps the lock it already had', () async {
      final storage = _MemoryStorage()
        ..local['${StorageKeys.generalSettings}_biz-1'] =
            '{"enablePasscode": true}';
      await AppLockRepository(storage, 'biz-1').savePin('1111');
      final container = ProviderContainer(
        overrides: [
          authProvider.overrideWithValue(const AuthState()),
          storageServiceProvider.overrideWith((ref) async => storage),
          currentBusinessProvider.overrideWithValue(
            const BusinessProfileModel(id: 'biz-1', name: 'Shop'),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(devicePasscodeProvider, (_, _) {});

      final settings = await container.read(devicePasscodeProvider.future);

      expect(settings, const DevicePasscodeSettings(appLock: true));
    });

    testWidgets('no lock screen on another device', (tester) async {
      await _pumpApp(
        tester,
        storage: _MemoryStorage(),
        otp: _FakeOtpService(),
      );

      expect(find.text('Enter passcode'), findsNothing);
      expect(find.text('home'), findsOneWidget);
    });
  });

  group('lock screen', () {
    testWidgets('unlocks with the right PIN', (tester) async {
      final storage = await _deviceWith('1111', _bothOn);
      await _pumpApp(tester, storage: storage, otp: _FakeOtpService());

      await tester.enterText(find.byType(TextField), '1111');
      await _tap(tester, 'Unlock');

      expect(find.text('Enter passcode'), findsNothing);
    });

    testWidgets('forgot PIN: verify OTP and set a new passcode', (
      tester,
    ) async {
      final storage = await _deviceWith('1111', _bothOn);
      final otp = _FakeOtpService();
      final container = await _pumpApp(tester, storage: storage, otp: otp);

      await _verifyPhone(tester);
      await _tap(tester, 'Set new passcode');
      await tester.enterText(
        find.byKey(const ValueKey('passcode-reset-new-pin')),
        '2222',
      );
      await tester.enterText(
        find.byKey(const ValueKey('passcode-reset-confirm-pin')),
        '2223',
      );
      await _tap(tester, 'Save passcode');
      expect(find.text('Passcodes do not match.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('passcode-reset-confirm-pin')),
        '2222',
      );
      await _tap(tester, 'Save passcode');

      expect(tester.takeException(), isNull);
      expect(otp.sentTo, ['919876543210']);
      expect(find.text('home'), findsOneWidget);
      expect(find.text('Reset passcode'), findsNothing);
      expect(
        container.read(appLockProvider).status,
        AppLockStatus.unlocked,
      );
      final repo = AppLockRepository(storage, 'biz-1');
      expect(await repo.verifyPin('2222'), isTrue);
      expect(await repo.verifyPin('1111'), isFalse);
      expect(container.read(devicePasscodeProvider).value, _bothOn);
    });

    testWidgets('forgot PIN: verify OTP and turn the passcode off', (
      tester,
    ) async {
      final storage = await _deviceWith('1111', _bothOn);
      final container = await _pumpApp(
        tester,
        storage: storage,
        otp: _FakeOtpService(),
      );

      await _verifyPhone(tester);
      await _tap(tester, 'Turn off passcode');

      expect(tester.takeException(), isNull);
      expect(find.text('Reset passcode'), findsNothing);
      expect(
        container.read(appLockProvider).status,
        AppLockStatus.disabled,
      );
      expect(
        container.read(devicePasscodeProvider).value,
        DevicePasscodeSettings.off,
      );
      expect(await AppLockRepository(storage, 'biz-1').hasPinHash(), isFalse);
    });

    testWidgets('a wrong OTP changes nothing', (tester) async {
      final storage = await _deviceWith('1111', _bothOn);
      await _pumpApp(tester, storage: storage, otp: _FakeOtpService());

      await _tap(tester, 'Forgot PIN?');
      await _tap(tester, 'Send OTP');
      await tester.enterText(
        find.byKey(const ValueKey('passcode-reset-otp')),
        '000000',
      );
      await _tap(tester, 'Verify OTP');

      expect(
        find.text('Invalid OTP. Please check and try again.'),
        findsOneWidget,
      );
      expect(find.text('Turn off passcode'), findsNothing);

      await _tap(tester, 'Cancel');
      expect(find.text('Enter passcode'), findsOneWidget);
    });
  });

  group('prompts inside the app', () {
    Widget actions(List<bool> allowed) {
      return Scaffold(
        body: Consumer(
          builder: (context, ref, _) => Column(
            children: [
              TextButton(
                onPressed: () async => allowed.add(
                  await requireTransactionPasscode(context, ref),
                ),
                child: const Text('edit'),
              ),
              TextButton(
                onPressed: () =>
                    AppLockSettingsActions.setEditDelete(context, ref, false),
                child: const Text('disable'),
              ),
            ],
          ),
        ),
      );
    }

    const editOnly = DevicePasscodeSettings(editDelete: true);

    testWidgets('forgot PIN while editing lets the edit continue', (
      tester,
    ) async {
      final storage = await _deviceWith('1111', editOnly);
      final allowed = <bool>[];
      await _pumpApp(
        tester,
        storage: storage,
        otp: _FakeOtpService(),
        home: actions(allowed),
      );

      await _tap(tester, 'edit');
      await _verifyPhone(tester);
      await _tap(tester, 'Turn off passcode');

      expect(tester.takeException(), isNull);
      expect(allowed, [true]);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('turning the setting off needs the PIN', (tester) async {
      final storage = await _deviceWith('1111', editOnly);
      final container = await _pumpApp(
        tester,
        storage: storage,
        otp: _FakeOtpService(),
        home: actions([]),
      );

      await _tap(tester, 'disable');
      await tester.enterText(find.byType(TextField), '9999');
      await _tap(tester, 'Continue');
      expect(find.textContaining('Incorrect passcode'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '1111');
      await _tap(tester, 'Continue');

      expect(
        container.read(devicePasscodeProvider).value,
        DevicePasscodeSettings.off,
      );
      expect(await AppLockRepository(storage, 'biz-1').hasPinHash(), isFalse);
    });
  });

  testWidgets('mobile keypad shows every digit', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: AppLockPinPad(onDigit: (_) {}, onBackspace: () {}),
          ),
        ),
      ),
    );

    for (var digit = 0; digit <= 9; digit++) {
      expect(find.text('$digit'), findsOneWidget);
    }
  });
}
