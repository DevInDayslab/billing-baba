import 'package:billing_baba/features/gst_reference/data/hsn_sac_catalog_loader.dart';
import 'package:billing_baba/features/gst_reference/models/hsn_sac_entry.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final hsnSacCatalogLoaderProvider = Provider<HsnSacCatalogLoader>(
  (ref) => const HsnSacCatalogLoader(),
);

final hsnSacCatalogProvider = FutureProvider<List<HsnSacEntry>>((ref) async {
  final loader = ref.watch(hsnSacCatalogLoaderProvider);
  return loader.load();
});
