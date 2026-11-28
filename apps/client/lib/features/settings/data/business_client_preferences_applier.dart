import 'dart:convert';

import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/settings/data/business_client_preferences_keys.dart';
import 'package:billing_baba/features/settings/repositories/print_settings_repository.dart';

/// Writes pulled `client_preferences` blobs into business-scoped SharedPreferences.
class BusinessClientPreferencesApplier {
  const BusinessClientPreferencesApplier(this._storage);

  final StorageService _storage;

  /// Returns true when any known preference key was updated.
  bool apply({
    required String businessId,
    required Map<String, dynamic> preferences,
  }) {
    var changed = false;
    for (final key in BusinessClientPreferenceKeys.all) {
      final value = preferences[key];
      if (value is! Map) continue;
      final map = Map<String, dynamic>.from(value);
      if (key == BusinessClientPreferenceKeys.print) {
        PrintSettingsRepository(_storage, businessId).applyFromCloudJson(map);
        changed = true;
        continue;
      }
      final storageKey = BusinessClientPreferenceKeys.storageKeyFor(
        key,
        businessId,
      );
      _storage.write(storageKey, jsonEncode(map));
      changed = true;
    }
    return changed;
  }
}
