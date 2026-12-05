import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/settings/data/business_client_preferences_keys.dart';
import 'package:billing_baba/features/settings/data/business_client_preferences_sync.dart';
import 'package:billing_baba/features/settings/models/general_settings.dart';

class GeneralSettingsRepository {
  GeneralSettingsRepository(
    this._storage,
    this._businessId, {
    BusinessClientPreferencesSync? cloudSync,
  }) : _cloudSync = cloudSync;

  final StorageService _storage;
  final String _businessId;
  final BusinessClientPreferencesSync? _cloudSync;

  String get _settingsKey => '${StorageKeys.generalSettings}_$_businessId';

  String get _lastBackupKey => '${StorageKeys.lastLocalBackupAt}_$_businessId';

  String get _autoBackupErrorKey =>
      '${StorageKeys.autoBackupLastError}_$_businessId';

  Future<GeneralSettings> load() async {
    final raw = _storage.read(_settingsKey);
    if (raw == null || raw.isEmpty) {
      return GeneralSettings.defaults();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return GeneralSettings.defaults();
      }
      final loaded = GeneralSettings.fromJson(
        decoded,
      ).copyWith(appPasscode: '');
      final legacyPin = decoded['appPasscode'];
      if (legacyPin is String && legacyPin.isNotEmpty) {
        await save(loaded);
      }
      return loaded;
    } on Object {
      return GeneralSettings.defaults();
    }
  }

  Future<void> save(GeneralSettings settings) async {
    final redacted = settings.copyWith(appPasscode: '');
    await _storage.write(_settingsKey, jsonEncode(redacted.toJson()));
    await _cloudSync?.pushPreference(
      BusinessClientPreferenceKeys.general,
      redacted.toJson(),
    );
  }

  DateTime? readLastBackupAt() {
    final raw = _storage.read(_lastBackupKey);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  Future<void> recordLastBackupAt(DateTime at) async {
    await _storage.write(_lastBackupKey, at.toUtc().toIso8601String());
  }

  String? readAutoBackupLastError() {
    final raw = _storage.read(_autoBackupErrorKey);
    if (raw == null || raw.isEmpty) return null;
    return raw;
  }

  Future<void> recordAutoBackupLastError(String message) async {
    await _storage.write(_autoBackupErrorKey, message.trim());
  }

  Future<void> clearAutoBackupLastError() async {
    await _storage.remove(_autoBackupErrorKey);
  }
}
