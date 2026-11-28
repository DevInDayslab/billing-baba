import 'dart:convert';

import 'package:billing_baba/features/gst_reference/models/hsn_sac_entry.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Loads the offline HSN/SAC master bundled under [assetPath].
///
/// Source: converted CBIC/GST directory (see `assets/data/hsn_sac_master.json`).
class HsnSacCatalogLoader {
  const HsnSacCatalogLoader({
    this.assetPath = 'assets/data/hsn_sac_master.json',
  });

  final String assetPath;

  static List<HsnSacEntry>? _cached;

  Future<List<HsnSacEntry>> load({bool forceReload = false}) async {
    if (!forceReload && _cached != null) {
      return _cached!;
    }
    final raw = await rootBundle.loadString(assetPath);
    final parsed = await compute(_parseCatalogJson, raw);
    _cached = parsed;
    return parsed;
  }

  static List<HsnSacEntry> filterByScope(
    List<HsnSacEntry> source,
    HsnSacPickerScope scope,
  ) {
    return switch (scope) {
      HsnSacPickerScope.goods => source.where((e) => e.isGoods).toList(),
      HsnSacPickerScope.services => source.where((e) => e.isService).toList(),
      HsnSacPickerScope.all => source,
    };
  }

  static List<HsnSacEntry> search(
    List<HsnSacEntry> source,
    String query,
  ) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) {
      return source;
    }
    final tokens = normalized
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty)
        .toList(growable: false);
    if (tokens.isEmpty) {
      return source;
    }

    return source
        .where((entry) {
          final haystack = '${entry.code} ${entry.description}'.toLowerCase();
          for (final token in tokens) {
            if (!haystack.contains(token)) {
              return false;
            }
          }
          return true;
        })
        .toList(growable: false);
  }
}

List<HsnSacEntry> _parseCatalogJson(String raw) {
  final decoded = jsonDecode(raw);
  if (decoded is! List<dynamic>) {
    return const [];
  }
  final entries = <HsnSacEntry>[];
  for (final item in decoded) {
    if (item is! Map<String, dynamic>) continue;
    final entry = HsnSacEntry.fromJson(item);
    if (entry.code.isEmpty) continue;
    entries.add(entry);
  }
  return entries;
}
