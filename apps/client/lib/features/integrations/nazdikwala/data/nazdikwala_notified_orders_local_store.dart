import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/services/storage_service.dart';

/// Online order ids that already produced an in-app notification.
abstract final class NazdikwalaNotifiedOrdersLocalStore {
  static Set<String> readNotifiedIds(
    StorageService storage,
    String businessId,
  ) {
    final raw = storage.read(
      StorageKeys.nazdikwalaNotifiedOrderIdsFor(businessId),
    );
    if (raw == null || raw.isEmpty) return {};
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) => e.toString()).toSet();
    } on Object {
      return {};
    }
  }

  static Future<void> addNotifiedId(
    StorageService storage,
    String businessId,
    String onlineOrderId,
  ) async {
    final ids = readNotifiedIds(storage, businessId)..add(onlineOrderId);
    await storage.write(
      StorageKeys.nazdikwalaNotifiedOrderIdsFor(businessId),
      jsonEncode(ids.toList()),
    );
  }

  static Future<void> clear(StorageService storage, String businessId) async {
    await storage.remove(StorageKeys.nazdikwalaNotifiedOrderIdsFor(businessId));
  }
}
