import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/app_lock/data/app_passcode_crypto.dart';

/// Per-device PIN hash in secure storage (not synced).
class AppLockRepository {
  AppLockRepository(this._storage, this._businessId);

  final StorageService _storage;
  final String _businessId;

  Future<bool> hasPin() async {
    final hash = await _storage.readSecure(_hashKey);
    final salt = await _storage.readSecure(_saltKey);
    return hash != null &&
        hash.isNotEmpty &&
        salt != null &&
        salt.isNotEmpty;
  }

  Future<void> savePin(String pin) async {
    if (!RegExp(AppPasscodeCrypto.pinPattern).hasMatch(pin)) {
      throw ArgumentError('PIN must be 4 digits');
    }
    final salt = AppPasscodeCrypto.generateSalt();
    final hash = AppPasscodeCrypto.hashPin(pin, salt);
    await _storage.writeSecure(_saltKey, salt);
    await _storage.writeSecure(_hashKey, hash);
  }

  Future<bool> verifyPin(String pin) async {
    final hash = await _storage.readSecure(_hashKey);
    final salt = await _storage.readSecure(_saltKey);
    if (hash == null || salt == null) return false;
    return AppPasscodeCrypto.verifyPin(pin: pin, salt: salt, storedHash: hash);
  }

  Future<void> clearPin() async {
    await _storage.deleteSecure(_hashKey);
    await _storage.deleteSecure(_saltKey);
  }

  String get _hashKey => StorageKeys.appPasscodeHashFor(_businessId);
  String get _saltKey => StorageKeys.appPasscodeSaltFor(_businessId);
}
