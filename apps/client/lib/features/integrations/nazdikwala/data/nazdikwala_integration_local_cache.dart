import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_integration_models.dart';

/// Per-business snapshot of the last known Nazdikwala integration status.
abstract final class NazdikwalaIntegrationLocalCache {
  static NazdikwalaIntegrationStatus? read(
    StorageService storage,
    String businessId,
  ) {
    final raw = storage.read(
      StorageKeys.nazdikwalaIntegrationStatusFor(businessId),
    );
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return NazdikwalaIntegrationStatus.fromJson(json);
    } on Object {
      return null;
    }
  }

  static Future<void> write(
    StorageService storage,
    String businessId,
    NazdikwalaIntegrationStatus status,
  ) async {
    if (!status.connected) {
      await clear(storage, businessId);
      return;
    }
    await storage.write(
      StorageKeys.nazdikwalaIntegrationStatusFor(businessId),
      jsonEncode(status.toJson()),
    );
  }

  static Future<void> clear(StorageService storage, String businessId) async {
    await storage.remove(
      StorageKeys.nazdikwalaIntegrationStatusFor(businessId),
    );
  }
}
