import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/dashboard/application/global_search_service.dart';
import 'package:billing_baba/features/dashboard/models/global_search_result.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_search_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'global_search_provider.g.dart';

@riverpod
class GlobalSearchQuery extends _$GlobalSearchQuery {
  @override
  String build() => '';

  void setQuery(String value) => state = value;
}

@riverpod
Future<List<GlobalSearchResult>> globalSearchResults(Ref ref) async {
  final query = ref.watch(globalSearchQueryProvider);
  // Business id only. Watching the profile object, the search service, or the
  // inventory index restarts this future whenever those rebuild (the catalog
  // stream emits again about a second after home opens) and the panel flips
  // back to a spinner for the same query.
  ref.watch(currentBusinessProvider.select((business) => business?.id));
  if (query.trim().length < 2) return const [];

  final service = await ref.read(globalSearchServiceProvider.future);
  return service.searchAll(query);
}

/// Local item matches. Kept out of [globalSearchResults] so a catalog refresh
/// updates this list without re-querying parties, invoices, and bills.
final globalSearchItemResultsProvider = Provider<List<GlobalSearchResult>>((
  ref,
) {
  final query = ref.watch(globalSearchQueryProvider);
  if (query.trim().length < 2) return const [];

  final engine = ref.watch(inventorySearchEngineProvider);
  final items = ref.watch(inventoryItemListProvider);
  return searchInventoryItems(
    engine,
    items,
    query: query,
  ).take(8).map((item) {
    return GlobalSearchResult(
      type: GlobalSearchResultType.item,
      id: item.id,
      title: item.name,
      subtitle: item.baseUnitShortName ?? item.type.name,
    );
  }).toList();
});

List<GlobalSearchResult> mergeGlobalSearchResults(
  List<GlobalSearchResult> documents,
  List<GlobalSearchResult> items,
) {
  if (items.isEmpty) return documents;
  if (documents.isEmpty) return items;
  return [...documents, ...items];
}
