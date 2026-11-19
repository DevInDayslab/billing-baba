import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/settings/data/business_client_preferences_keys.dart';
import 'package:billing_baba/features/settings/data/business_client_preferences_sync.dart';
import 'package:billing_baba/features/settings/models/party_settings.dart';
import 'package:billing_baba/features/settings/models/reminder_settings.dart';

class ReminderSettingsRepository {
  ReminderSettingsRepository(
    this._storage,
    this._businessId, {
    BusinessClientPreferencesSync? cloudSync,
  }) : _cloudSync = cloudSync;

  final StorageService _storage;
  final String _businessId;
  final BusinessClientPreferencesSync? _cloudSync;

  String get _settingsKey => '${StorageKeys.reminderSettings}_$_businessId';

  Future<ReminderSettings> load({PartySettings? legacyPartySettings}) async {
    final raw = _storage.read(_settingsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          return ReminderSettings.fromJson(decoded);
        }
      } on Object {
        // fall through to legacy seed
      }
    }

    if (legacyPartySettings != null) {
      return ReminderSettings.fromLegacyPartySettings(
        paymentReminderEnabled: legacyPartySettings.paymentReminderEnabled,
        paymentReminderDueDays: legacyPartySettings.paymentReminderDueDays,
        reminderAdditionalMessage:
            legacyPartySettings.reminderAdditionalMessage,
      );
    }

    return ReminderSettings.defaults();
  }

  Future<void> save(ReminderSettings settings) async {
    await _storage.write(_settingsKey, jsonEncode(settings.toJson()));
    await _cloudSync?.pushPreference(
      BusinessClientPreferenceKeys.reminders,
      settings.toJson(),
    );
  }
}