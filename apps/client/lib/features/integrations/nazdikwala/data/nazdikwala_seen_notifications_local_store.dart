import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/services/storage_service.dart';

/// Nazdik Wala inbox entries Billing Baba has already announced.
abstract final class NazdikwalaSeenNotificationsLocalStore {
  /// Comfortably more than one inbox page.
  static const _keep = 300;

  /// Null before the first inbox was ever read on this device.
  static Set<String>? read(StorageService storage, String businessId) {
    final raw = storage.read(
      StorageKeys.nazdikwalaSeenNotificationIdsFor(businessId),
    );
    if (raw == null || raw.isEmpty) return null;
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .map((id) => id.toString())
          .toSet();
    } on Object {
      return null;
    }
  }

  /// [ids] newest first; the oldest beyond the limit are forgotten.
  static Future<void> write(
    StorageService storage,
    String businessId,
    Iterable<String> ids,
  ) {
    return storage.write(
      StorageKeys.nazdikwalaSeenNotificationIdsFor(businessId),
      jsonEncode({...ids}.take(_keep).toList()),
    );
  }
}
