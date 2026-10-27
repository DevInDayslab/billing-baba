import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/settings/data/business_client_preferences_keys.dart';
import 'package:billing_baba/features/settings/data/business_client_preferences_sync.dart';

class ItemSettingsRepository {
  ItemSettingsRepository(
    this._storageService,
    this._businessId, {
    BusinessClientPreferencesSync? cloudSync,
  }) : _cloudSync = cloudSync;

  final StorageService _storageService;
  final String _businessId;
  final BusinessClientPreferencesSync? _cloudSync;

  String get _key => '${StorageKeys.itemSettings}_$_businessId';

  Future<ItemSettings> load() async {
    final raw = _storageService.read(_key);
    if (raw == null || raw.isEmpty) {
      return ItemSettings.defaults();
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return ItemSettings.defaults();
      }
      return ItemSettings.fromJson(decoded);
    } on Object {
      return ItemSettings.defaults();
    }
  }

  Future<void> save(ItemSettings settings) async {
    final json = settings.toJson();
    await _storageService.write(_key, jsonEncode(json));
    await _cloudSync?.pushPreference(BusinessClientPreferenceKeys.item, json);
  }
}
