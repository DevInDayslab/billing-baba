import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/app_lock/data/app_passcode_crypto.dart';

/// Stores salted passcode hash in secure device storage (never synced).
class AppLockRepository {
  AppLockRepository(this._storage, this._businessId);

  final StorageService _storage;
  final String _businessId;

  String get _secureKey => StorageKeys.appPasscodeHashFor(_businessId);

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
      return AppPasscodeCrypto.verifyPin(pin: pin, salt: salt, expectedHash: hash);
    } on Object {
      return false;
    }
  }

  Future<void> clearPin() async {
    await _storage.deleteSecure(_secureKey);
  }
}
