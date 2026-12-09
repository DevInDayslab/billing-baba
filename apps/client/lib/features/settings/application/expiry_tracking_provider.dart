import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/settings/application/business_client_preferences_sync_provider.dart';
import 'package:billing_baba/features/settings/models/expiry_tracking_settings.dart';
import 'package:billing_baba/features/settings/repositories/expiry_tracking_settings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final expiryTrackingSettingsRepositoryProvider =
    FutureProvider<ExpiryTrackingSettingsRepository>((ref) async {
      final storage = await ref.watch(storageServiceProvider.future);
      final businessId = ref.watch(currentBusinessProvider)?.id ?? '';
      final cloudSync = await ref.watch(
        businessClientPreferencesSyncProvider.future,
      );
      return ExpiryTrackingSettingsRepository(
        storage,
        businessId,
        cloudSync: cloudSync,
      );
    });

class ExpiryTrackingNotifier extends AsyncNotifier<ExpiryTrackingSettings> {
  @override
  Future<ExpiryTrackingSettings> build() async {
    final repository = await ref.watch(
      expiryTrackingSettingsRepositoryProvider.future,
    );
    return repository.load();
  }

  Future<void> _save(ExpiryTrackingSettings next) async {
    final repository = await ref.read(
      expiryTrackingSettingsRepositoryProvider.future,
    );
    await repository.save(next);
    state = AsyncData(next);
  }

  Future<void> setEnabled(bool enabled) async {
    final current = state.value ?? await future;
    await _save(current.copyWith(enabled: enabled));
  }

  Future<void> setWarnDays(int days) async {
    final current = state.value ?? await future;
    await _save(current.copyWith(warnDays: days));
  }
}

final expiryTrackingProvider =
    AsyncNotifierProvider<ExpiryTrackingNotifier, ExpiryTrackingSettings>(
      ExpiryTrackingNotifier.new,
    );

/// Current settings, or the defaults (off) while loading or on error.
final expiryTrackingValueProvider = Provider<ExpiryTrackingSettings>((ref) {
  return ref.watch(expiryTrackingProvider).value ??
      ExpiryTrackingSettings.defaults;
});

/// True when the business-wide "Track expiry dates" switch is on.
final expiryTrackingEnabledProvider = Provider<bool>((ref) {
  return ref.watch(expiryTrackingValueProvider).enabled;
});
