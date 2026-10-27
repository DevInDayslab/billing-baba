import 'dart:convert';

import 'package:billing_baba/features/settings/data/business_settings_local_source.dart';
import 'package:billing_baba/features/settings/data/business_settings_master_repository.dart';

/// Merges a settings module JSON blob into `business_settings.client_preferences` and enqueues sync.
class BusinessClientPreferencesSync {
  BusinessClientPreferencesSync({
    required BusinessSettingsMasterRepository master,
    required BusinessSettingsLocalSource local,
    required String Function() businessIdReader,
  })  : _master = master,
        _local = local,
        _businessIdReader = businessIdReader;

  final BusinessSettingsMasterRepository _master;
  final BusinessSettingsLocalSource _local;
  final String Function() _businessIdReader;

  Future<void> pushPreference(
    String preferenceKey,
    Map<String, dynamic> value,
  ) async {
    final businessId = _businessIdReader().trim();
    if (businessId.isEmpty) return;

    final row = await _local.getByBusinessId(businessId);
    final merged = <String, dynamic>{};
    final raw = row?.clientPreferences;
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          merged.addAll(Map<String, dynamic>.from(decoded));
        }
      } on Object {
        // Overwrite corrupt blob with fresh merge.
      }
    }
    merged[preferenceKey] = value;
    await _master.upsert(
      UpdateBusinessSettingsRequest(clientPreferences: merged),
    );
  }
}
