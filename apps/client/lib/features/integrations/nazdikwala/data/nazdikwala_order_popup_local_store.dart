import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/services/storage_service.dart';

/// Tracks Nazdikwala orders the user dismissed from the pop-up without acting.
abstract final class NazdikwalaOrderPopupLocalStore {
  static Set<String> readDismissedIds(
    StorageService storage,
    String businessId,
  ) {
    final raw = storage.read(
      StorageKeys.nazdikwalaDismissedOrderPopupsFor(businessId),
    );
    if (raw == null || raw.isEmpty) return {};
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) => e.toString()).toSet();
    } on Object {
      return {};
    }
  }

  static Future<void> addDismissedId(
    StorageService storage,
    String businessId,
    String onlineOrderId,
  ) async {
    final ids = readDismissedIds(storage, businessId)..add(onlineOrderId);
    await storage.write(
      StorageKeys.nazdikwalaDismissedOrderPopupsFor(businessId),
      jsonEncode(ids.toList()),
    );
  }

  static Future<void> clear(
    StorageService storage,
    String businessId,
  ) async {
    await storage.remove(
      StorageKeys.nazdikwalaDismissedOrderPopupsFor(businessId),
    );
  }
}
