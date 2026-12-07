import 'dart:convert';

import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/settings/data/business_client_preferences_keys.dart';
import 'package:billing_baba/features/settings/data/business_client_preferences_sync.dart';
import 'package:billing_baba/features/settings/models/expiry_tracking_settings.dart';

class ExpiryTrackingSettingsRepository {
  ExpiryTrackingSettingsRepository(
    this._storage,
    this._businessId, {
    BusinessClientPreferencesSync? cloudSync,
  }) : _cloudSync = cloudSync;

  final StorageService _storage;
  final String _businessId;
  final BusinessClientPreferencesSync? _cloudSync;

  String get _key => BusinessClientPreferenceKeys.storageKeyFor(
    BusinessClientPreferenceKeys.expiryTracking,
    _businessId,
  );

  Future<ExpiryTrackingSettings> load() async {
    final raw = _storage.read(_key);
    if (raw == null || raw.isEmpty) return ExpiryTrackingSettings.defaults;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return ExpiryTrackingSettings.defaults;
      }
      return ExpiryTrackingSettings.fromJson(decoded);
    } on Object {
      return ExpiryTrackingSettings.defaults;
    }
  }

  Future<void> save(ExpiryTrackingSettings settings) async {
    final json = settings.toJson();
    await _storage.write(_key, jsonEncode(json));
    await _cloudSync?.pushPreference(
      BusinessClientPreferenceKeys.expiryTracking,
      json,
    );
  }
}
