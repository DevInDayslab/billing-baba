import 'dart:convert';

import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/settings/application/expiry_tracking_provider.dart';
import 'package:billing_baba/features/settings/data/business_client_preferences_applier.dart';
import 'package:billing_baba/features/settings/data/business_client_preferences_keys.dart';
import 'package:billing_baba/features/settings/models/expiry_tracking_settings.dart';
import 'package:billing_baba/features/settings/repositories/expiry_tracking_settings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<StorageService> _storage([Map<String, Object> seed = const {}]) async {
  SharedPreferences.setMockInitialValues(seed);
  final storage = StorageService(preferences: await SharedPreferences.getInstance());
  return storage;
}

void main() {
  group('ExpiryTrackingSettings', () {
    test('defaults are off with a 30 day window', () {
      expect(ExpiryTrackingSettings.defaults.enabled, isFalse);
      expect(ExpiryTrackingSettings.defaults.warnDays, 30);
      final parsed = ExpiryTrackingSettings.fromJson(null);
      expect(parsed.enabled, isFalse);
      expect(parsed.warnDays, 30);
    });

    test('invalid or out-of-range warnDays is repaired', () {
      expect(
        ExpiryTrackingSettings.fromJson({'enabled': true, 'warnDays': 0})
            .warnDays,
        30,
      );
      expect(
        ExpiryTrackingSettings.fromJson({'warnDays': -5}).warnDays,
        30,
      );
      expect(
        ExpiryTrackingSettings.fromJson({'warnDays': 9999}).warnDays,
        365,
      );
      expect(
        ExpiryTrackingSettings.fromJson({'warnDays': 'abc'}).warnDays,
        30,
      );
      expect(
        ExpiryTrackingSettings.fromJson({'warnDays': '45'}).warnDays,
        45,
      );
    });

    test('json round trip', () {
      const s = ExpiryTrackingSettings(enabled: true, warnDays: 60);
      final back = ExpiryTrackingSettings.fromJson(s.toJson());
      expect(back.enabled, isTrue);
      expect(back.warnDays, 60);
    });

    test('copyWith clamps warnDays', () {
      final s = ExpiryTrackingSettings.defaults.copyWith(warnDays: 1000);
      expect(s.warnDays, 365);
    });
  });

  group('ExpiryTrackingSettingsRepository', () {
    test('load returns defaults when nothing saved', () async {
      final repo = ExpiryTrackingSettingsRepository(await _storage(), 'biz-1');
      expect((await repo.load()).enabled, isFalse);
    });

    test('save then load round-trips per business', () async {
      final storage = await _storage();
      await ExpiryTrackingSettingsRepository(storage, 'biz-1').save(
        const ExpiryTrackingSettings(enabled: true, warnDays: 14),
      );
      final same = await ExpiryTrackingSettingsRepository(storage, 'biz-1').load();
      expect(same.enabled, isTrue);
      expect(same.warnDays, 14);
      final other = await ExpiryTrackingSettingsRepository(storage, 'biz-2').load();
      expect(other.enabled, isFalse);
    });

    test('corrupt stored value falls back to defaults', () async {
      final storage = await _storage();
      await storage.write(
        BusinessClientPreferenceKeys.storageKeyFor(
          BusinessClientPreferenceKeys.expiryTracking,
          'biz-1',
        ),
        'not json',
      );
      final loaded = await ExpiryTrackingSettingsRepository(storage, 'biz-1').load();
      expect(loaded.enabled, isFalse);
    });
  });

  test('cloud preference blob is applied to local storage', () async {
    final storage = await _storage();
    final changed = BusinessClientPreferencesApplier(storage).apply(
      businessId: 'biz-1',
      preferences: {
        BusinessClientPreferenceKeys.expiryTracking: {
          'enabled': true,
          'warnDays': 21,
        },
      },
    );
    expect(changed, isTrue);
    final raw = storage.read(
      BusinessClientPreferenceKeys.storageKeyFor(
        BusinessClientPreferenceKeys.expiryTracking,
        'biz-1',
      ),
    );
    expect(jsonDecode(raw!)['warnDays'], 21);
    final loaded = await ExpiryTrackingSettingsRepository(storage, 'biz-1').load();
    expect(loaded.enabled, isTrue);
    expect(loaded.warnDays, 21);
  });

  group('expiryTrackingProvider', () {
    Future<ProviderContainer> container(StorageService storage) async {
      final c = ProviderContainer(
        overrides: [
          expiryTrackingSettingsRepositoryProvider.overrideWith(
            (ref) async => ExpiryTrackingSettingsRepository(storage, 'biz-1'),
          ),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('is off by default and toggles persist', () async {
      final storage = await _storage();
      final c = await container(storage);
      expect(await c.read(expiryTrackingProvider.future), isNotNull);
      expect(c.read(expiryTrackingEnabledProvider), isFalse);

      await c.read(expiryTrackingProvider.notifier).setEnabled(true);
      await c.read(expiryTrackingProvider.notifier).setWarnDays(45);
      expect(c.read(expiryTrackingEnabledProvider), isTrue);
      expect(c.read(expiryTrackingValueProvider).warnDays, 45);

      final reloaded = await ExpiryTrackingSettingsRepository(storage, 'biz-1').load();
      expect(reloaded.enabled, isTrue);
      expect(reloaded.warnDays, 45);
    });

    test('value provider falls back to defaults while loading', () async {
      final c = await container(await _storage());
      expect(c.read(expiryTrackingEnabledProvider), isFalse);
      expect(c.read(expiryTrackingValueProvider).warnDays, 30);
    });
  });
}
