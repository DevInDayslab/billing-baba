import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Set<String> _parseInactiveIds(String? raw) {
  if (raw == null || raw.isEmpty) return {};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return {};
    return decoded.map((e) => e.toString()).toSet();
  } on Object {
    return {};
  }
}

Future<void> _persistInactiveIds(
  StorageService storage,
  Set<String> ids,
) {
  final encoded = jsonEncode(ids.toList()..sort());
  return storage.write(StorageKeys.companyListInactiveBusinessIds, encoded);
}

class CompanyListInactiveIds extends AsyncNotifier<Set<String>> {
  @override
  Future<Set<String>> build() async {
    final storage = await ref.read(storageServiceProvider.future);
    return _parseInactiveIds(
      storage.read(StorageKeys.companyListInactiveBusinessIds),
    );
  }

  bool isMarkedInactive(String businessId) {
    return state.asData?.value.contains(businessId) ?? false;
  }

  Future<void> markInactive(String businessId) async {
    final storage = await ref.read(storageServiceProvider.future);
    final updated = {...?state.asData?.value, businessId};
    state = AsyncData(updated);
    await _persistInactiveIds(storage, updated);
  }

  Future<void> markActive(String businessId) async {
    final storage = await ref.read(storageServiceProvider.future);
    final current = state.asData?.value ?? {};
    if (!current.contains(businessId)) return;
    final updated = {...current}..remove(businessId);
    state = AsyncData(updated);
    await _persistInactiveIds(storage, updated);
  }
}

final companyListInactiveProvider =
    AsyncNotifierProvider<CompanyListInactiveIds, Set<String>>(
      CompanyListInactiveIds.new,
    );
