import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/app_lock/data/app_passcode_crypto.dart';
import 'package:billing_baba/features/app_lock/domain/device_passcode_settings.dart';

/// Stores the salted passcode hash and the on/off switches in secure device
/// storage (never synced).
class AppLockRepository {
  AppLockRepository(this._storage, this.businessId);

  final StorageService _storage;

  /// Company this passcode belongs to (empty while none is known).
  final String businessId;

  String get _secureKey => StorageKeys.appPasscodeHashFor(businessId);

  String get _settingsKey => StorageKeys.devicePasscodeSettingsFor(businessId);

  /// Reads this device's passcode switches. Everything is off without a PIN.
  ///
  /// [legacy] supplies the old synced switches. It is used once, for a device
  /// that already had a PIN before the switches became device-only.
  Future<DevicePasscodeSettings> loadSettings({
    required Future<DevicePasscodeSettings> Function() legacy,
  }) async {
    if (businessId.isEmpty || !await hasPinHash()) {
      return DevicePasscodeSettings.off;
    }

    final raw = await _storage.readSecure(_settingsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        return DevicePasscodeSettings.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      } on Object {
        // Corrupt record: rebuild it below.
      }
    }

    final migrated = await legacy();
    await saveSettings(migrated);
    return migrated;
  }

  Future<void> saveSettings(DevicePasscodeSettings settings) async {
    await _storage.writeSecure(_settingsKey, jsonEncode(settings.toJson()));
  }

  Future<bool> hasPinHash() async {
    final raw = await _storage.readSecure(_secureKey);
    return raw != null && raw.isNotEmpty;
  }

  Future<void> savePin(String pin) async {
    if (!AppPasscodeCrypto.isValidPin(pin)) {
      throw ArgumentError('PIN must be 4 digits');
    }
    final salt = AppPasscodeCrypto.generateSalt();
    final hash = AppPasscodeCrypto.hashPin(pin: pin, salt: salt);
    final payload = jsonEncode({'salt': salt, 'hash': hash, 'v': 1});
    await _storage.writeSecure(_secureKey, payload);
  }

  Future<bool> verifyPin(String pin) async {
    final raw = await _storage.readSecure(_secureKey);
    if (raw == null || raw.isEmpty) return false;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final salt = decoded['salt'] as String?;
      final hash = decoded['hash'] as String?;
      if (salt == null || hash == null) return false;
      return AppPasscodeCrypto.verifyPin(
        pin: pin,
        salt: salt,
        expectedHash: hash,
      );
    } on Object {
      return false;
    }
  }

  Future<void> clearPin() async {
    await _storage.deleteSecure(_secureKey);
  }
}
