import 'dart:convert';

import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/settings/data/business_client_preferences_keys.dart';
import 'package:billing_baba/features/settings/data/business_client_preferences_sync.dart';
import 'package:billing_baba/features/settings/models/invoice_template_choice.dart';

/// The business's invoice template, kept with the other synced preferences
/// (pulled values are written here by BusinessClientPreferencesApplier).
class InvoiceTemplateRepository {
  InvoiceTemplateRepository(
    this._storage,
    this._businessId, {
    this._cloudSync,
  });

  final StorageService _storage;
  final String _businessId;
  final BusinessClientPreferencesSync? _cloudSync;

  String get _key => BusinessClientPreferenceKeys.storageKeyFor(
    BusinessClientPreferenceKeys.invoiceTemplate,
    _businessId,
  );

  InvoiceTemplateChoice load() {
    final raw = _storage.read(_key);
    if (raw == null || raw.isEmpty) return const InvoiceTemplateChoice();
    try {
      final decoded = jsonDecode(raw);
      return InvoiceTemplateChoice.fromJson(
        decoded is Map ? Map<String, dynamic>.from(decoded) : null,
      );
    } on FormatException {
      return const InvoiceTemplateChoice();
    }
  }

  /// Saves locally and merges into `client_preferences` (other keys such as
  /// `print_settings` are kept by [BusinessClientPreferencesSync.pushPreference]).
  Future<void> save(InvoiceTemplateChoice choice) async {
    final json = choice.toJson();
    await _storage.write(_key, jsonEncode(json));
    await _cloudSync?.pushPreference(
      BusinessClientPreferenceKeys.invoiceTemplate,
      json,
    );
  }
}
