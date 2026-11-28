import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/business/models/business_model.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_list_entry.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Map<String, SyncStatus> _parseSyncMap(String? raw) {
  if (raw == null || raw.isEmpty) return {};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return {};
    return decoded.map((key, value) {
      final status = value == 'off' ? SyncStatus.off : SyncStatus.on;
      return MapEntry(key.toString(), status);
    });
  } on Object {
    return {};
  }
}

Future<void> _persistSyncMap(
  StorageService storage,
  Map<String, SyncStatus> map,
) {
  final encoded = jsonEncode(
    map.map(
      (key, value) => MapEntry(key, value == SyncStatus.off ? 'off' : 'on'),
    ),
  );
  return storage.write(StorageKeys.companyListSyncByBusinessId, encoded);
}

class CompanyListSyncOverrides extends AsyncNotifier<Map<String, SyncStatus>> {
  @override
  Future<Map<String, SyncStatus>> build() async {
    final storage = await ref.read(storageServiceProvider.future);
    return _parseSyncMap(storage.read(StorageKeys.companyListSyncByBusinessId));
  }

  SyncStatus resolvedStatus(CompanyListEntry entry) {
    return state.asData?.value[entry.id] ?? entry.syncStatus;
  }

  Future<void> toggle(CompanyListEntry entry) async {
    final storage = await ref.read(storageServiceProvider.future);
    final current = resolvedStatus(entry);
    final next = current == SyncStatus.on ? SyncStatus.off : SyncStatus.on;
    final updated = {...?state.asData?.value, entry.id: next};
    state = AsyncData(updated);
    await _persistSyncMap(storage, updated);
    await ref
        .read(businessListProvider.notifier)
        .applySyncStatus(entry.id, next);
  }
}

final companyListSyncOverridesProvider =
    AsyncNotifierProvider<CompanyListSyncOverrides, Map<String, SyncStatus>>(
      CompanyListSyncOverrides.new,
    );
