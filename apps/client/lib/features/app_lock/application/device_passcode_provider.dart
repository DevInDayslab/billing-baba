import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_providers.dart';
import 'package:billing_baba/features/app_lock/domain/device_passcode_settings.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/sales/repositories/sale_invoice_settings_repository.dart';
import 'package:billing_baba/features/settings/repositories/general_settings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reads the old synced passcode switches, for the one-time move to
/// device-only settings.
final legacyPasscodeSettingsProvider =
    Provider<Future<DevicePasscodeSettings> Function()>((ref) {
      return () async {
        final storage = await ref.read(storageServiceProvider.future);
        final businessId = ref.read(currentBusinessProvider)?.id ?? '';
        // Local reads only: no cloud sync, so nothing is pushed.
        final general = await GeneralSettingsRepository(
          storage,
          businessId,
        ).load();
        final sales = await SaleInvoiceSettingsRepository(
          storage,
          businessId,
        ).load(firmId: businessId);
        return DevicePasscodeSettings(
          appLock: general.enablePasscode,
          editDelete: sales.passcodeForEditDeleteEnabled,
        );
      };
    });

final devicePasscodeProvider =
    AsyncNotifierProvider<DevicePasscodeNotifier, DevicePasscodeSettings>(
      DevicePasscodeNotifier.new,
    );

/// Passcode switches and PIN for the current business on this device.
class DevicePasscodeNotifier extends AsyncNotifier<DevicePasscodeSettings> {
  @override
  Future<DevicePasscodeSettings> build() async {
    final repo = await ref.watch(appLockRepositoryProvider.future);
    return repo.loadSettings(legacy: ref.read(legacyPasscodeSettingsProvider));
  }

  Future<bool> hasPin() async {
    final repo = await ref.read(appLockRepositoryProvider.future);
    return repo.hasPinHash();
  }

  Future<void> savePin(String pin) async {
    final repo = await ref.read(appLockRepositoryProvider.future);
    await repo.savePin(pin);
  }

  Future<void> setAppLock(bool enabled) async {
    final current = await future;
    await _write(current.copyWith(appLock: enabled));
  }

  Future<void> setEditDelete(bool enabled) async {
    final current = await future;
    await _write(current.copyWith(editDelete: enabled));
  }

  /// Switches every protection off on this device and removes the PIN.
  Future<void> turnOffAll() => _write(DevicePasscodeSettings.off);

  Future<void> _write(DevicePasscodeSettings next) async {
    final repo = await ref.read(appLockRepositoryProvider.future);
    await repo.saveSettings(next);
    if (!next.isAnyOn) {
      await repo.clearPin();
    }
    state = AsyncData(next);
  }
}
