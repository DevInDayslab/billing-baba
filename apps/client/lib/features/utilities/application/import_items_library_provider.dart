import 'dart:async';

import 'package:billing_baba/core/network/api_endpoints.dart';
import 'package:billing_baba/core/providers/api_client_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_categories_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_error_mapper.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/application/inventory_units_provider.dart';
import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/utilities/models/import_item_preview_row.dart';
import 'package:billing_baba/features/utilities/models/library_item.dart';
import 'package:billing_baba/shared/utils/validators.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// User-edited prices for a library item. Lives only on the client and is
/// applied to the business's own copy on import; the master catalogue is
/// never modified.
class LibraryPriceOverride {
  const LibraryPriceOverride({this.mrp, this.salePrice});

  final double? mrp;
  final double? salePrice;

  LibraryPriceOverride copyWith({double? mrp, double? salePrice}) {
    return LibraryPriceOverride(
      mrp: mrp ?? this.mrp,
      salePrice: salePrice ?? this.salePrice,
    );
  }
}

class ImportItemsLibraryState {
  const ImportItemsLibraryState({
    this.industries = const [],
    this.categories = const [],
    this.brands = const [],
    this.items = const [],
    this.selected = const {},
    this.priceOverrides = const {},
    this.industry,
    this.category,
    this.brand,
    this.search = '',
    this.isLoadingFilters = true,
    this.isLoadingItems = false,
    this.isImporting = false,
    this.importCompleted = 0,
    this.importTotal = 0,
    this.error,
  });

  final List<LibraryIndustry> industries;
  final List<LibraryCategory> categories;
  final List<String> brands;
  final List<LibraryItem> items;

  /// Selected items keyed by id; kept across category / brand changes.
  final Map<String, LibraryItem> selected;

  /// Edited prices keyed by library item id; kept across category changes.
  final Map<String, LibraryPriceOverride> priceOverrides;
  final String? industry;
  final String? category;
  final String? brand;
  final String search;
  final bool isLoadingFilters;
  final bool isLoadingItems;
  final bool isImporting;
  final int importCompleted;
  final int importTotal;
  final String? error;

  int get selectedCount => selected.length;

  double? mrpFor(LibraryItem item) =>
      priceOverrides[item.id]?.mrp ?? item.mrp;

  double salePriceFor(LibraryItem item) =>
      priceOverrides[item.id]?.salePrice ?? item.salePrice;

  bool get allVisibleSelected =>
      items.isNotEmpty && items.every((item) => selected.containsKey(item.id));

  ImportItemsLibraryState copyWith({
    List<LibraryIndustry>? industries,
    List<LibraryCategory>? categories,
    List<String>? brands,
    List<LibraryItem>? items,
    Map<String, LibraryItem>? selected,
    Map<String, LibraryPriceOverride>? priceOverrides,
    String? industry,
    String? category,
    String? brand,
    String? search,
    bool? isLoadingFilters,
    bool? isLoadingItems,
    bool? isImporting,
    int? importCompleted,
    int? importTotal,
    String? error,
    bool clearIndustry = false,
    bool clearCategory = false,
    bool clearBrand = false,
    bool clearError = false,
  }) {
    return ImportItemsLibraryState(
      industries: industries ?? this.industries,
      categories: categories ?? this.categories,
      brands: brands ?? this.brands,
      items: items ?? this.items,
      selected: selected ?? this.selected,
      priceOverrides: priceOverrides ?? this.priceOverrides,
      industry: clearIndustry ? null : (industry ?? this.industry),
      category: clearCategory ? null : (category ?? this.category),
      brand: clearBrand ? null : (brand ?? this.brand),
      search: search ?? this.search,
      isLoadingFilters: isLoadingFilters ?? this.isLoadingFilters,
      isLoadingItems: isLoadingItems ?? this.isLoadingItems,
      isImporting: isImporting ?? this.isImporting,
      importCompleted: importCompleted ?? this.importCompleted,
      importTotal: importTotal ?? this.importTotal,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

final importItemsLibraryProvider =
    NotifierProvider.autoDispose<
      ImportItemsLibraryNotifier,
      ImportItemsLibraryState
    >(ImportItemsLibraryNotifier.new);

class ImportItemsLibraryNotifier extends Notifier<ImportItemsLibraryState> {
  Timer? _searchDebounce;
  int _itemsRequestId = 0;

  @override
  ImportItemsLibraryState build() {
    ref.onDispose(() => _searchDebounce?.cancel());
    Future<void>.microtask(load);
    return const ImportItemsLibraryState();
  }

  Future<List<Map<String, dynamic>>> _getList(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    final raw = await _getRawList(path, query: query);
    return raw.whereType<Map<String, dynamic>>().toList();
  }

  Future<List<Object?>> _getRawList(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    final api = await ref.read(apiClientProvider.future);
    final response = await api.dio.get<Map<String, dynamic>>(
      path,
      queryParameters: query,
    );
    final data = response.data?['data'];
    return data is List ? data.cast<Object?>() : const [];
  }

  Future<void> load() async {
    state = state.copyWith(isLoadingFilters: true, clearError: true);
    try {
      final industries = (await _getList(
        ApiEndpoints.inventoryLibraryIndustries,
      )).map(LibraryIndustry.fromJson).toList();
      state = state.copyWith(industries: industries);
      await _reloadCategories(selectFirst: true);
    } on Object catch (error) {
      state = state.copyWith(
        isLoadingFilters: false,
        error: InventoryErrorMapper.messageFor(error),
      );
    }
  }

  Future<void> _reloadCategories({bool selectFirst = false}) async {
    final categories = (await _getList(
      ApiEndpoints.inventoryLibraryCategories,
      query: {if (state.industry != null) 'industry': state.industry},
    )).map(LibraryCategory.fromJson).toList();

    final nextCategory = selectFirst && categories.isNotEmpty
        ? categories.first.name
        : null;

    state = state.copyWith(
      categories: categories,
      isLoadingFilters: false,
      category: nextCategory,
      clearCategory: nextCategory == null,
      clearBrand: true,
      brands: const [],
    );
    await _reloadBrands();
    await _reloadItems();
  }

  Future<void> _reloadBrands() async {
    try {
      final raw = await _getRawList(
        ApiEndpoints.inventoryLibraryBrands,
        query: {
          if (state.industry != null) 'industry': state.industry,
          if (state.category != null) 'category': state.category,
        },
      );
      state = state.copyWith(brands: raw.whereType<String>().toList());
    } on Object {
      state = state.copyWith(brands: const []);
    }
  }

  Future<void> _reloadItems() async {
    final requestId = ++_itemsRequestId;
    state = state.copyWith(isLoadingItems: true, clearError: true);
    try {
      final items = (await _getList(
        ApiEndpoints.inventoryLibraryItems,
        query: {
          if (state.industry != null) 'industry': state.industry,
          if (state.category != null) 'category': state.category,
          if (state.brand != null) 'brand': state.brand,
          if (state.search.isNotEmpty) 'search': state.search,
          'limit': 500,
        },
      )).map(LibraryItem.fromJson).toList();
      if (requestId != _itemsRequestId) return;
      state = state.copyWith(items: items, isLoadingItems: false);
    } on Object catch (error) {
      if (requestId != _itemsRequestId) return;
      state = state.copyWith(
        isLoadingItems: false,
        error: InventoryErrorMapper.messageFor(error),
      );
    }
  }

  Future<void> selectIndustry(String? industry) async {
    state = state.copyWith(
      industry: industry,
      clearIndustry: industry == null,
      isLoadingFilters: true,
    );
    try {
      await _reloadCategories(selectFirst: true);
    } on Object catch (error) {
      state = state.copyWith(
        isLoadingFilters: false,
        error: InventoryErrorMapper.messageFor(error),
      );
    }
  }

  Future<void> selectCategory(String? category) async {
    state = state.copyWith(
      category: category,
      clearCategory: category == null,
      clearBrand: true,
    );
    await _reloadBrands();
    await _reloadItems();
  }

  Future<void> selectBrand(String? brand) async {
    state = state.copyWith(brand: brand, clearBrand: brand == null);
    await _reloadItems();
  }

  void setSearch(String value) {
    final trimmed = value.trim();
    if (trimmed == state.search) return;
    state = state.copyWith(search: trimmed);
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), _reloadItems);
  }

  void toggleItem(LibraryItem item, {required bool selected}) {
    final next = Map<String, LibraryItem>.of(state.selected);
    if (selected) {
      next[item.id] = item;
    } else {
      next.remove(item.id);
    }
    state = state.copyWith(selected: next);
  }

  void toggleAllVisible({required bool selected}) {
    final next = Map<String, LibraryItem>.of(state.selected);
    for (final item in state.items) {
      if (selected) {
        next[item.id] = item;
      } else {
        next.remove(item.id);
      }
    }
    state = state.copyWith(selected: next);
  }

  void clearSelection() => state = state.copyWith(selected: const {});

  void setMrp(LibraryItem item, double value) {
    final next = Map<String, LibraryPriceOverride>.of(state.priceOverrides);
    next[item.id] = (next[item.id] ?? const LibraryPriceOverride()).copyWith(
      mrp: value,
    );
    state = state.copyWith(priceOverrides: next);
  }

  void setSalePrice(LibraryItem item, double value) {
    final next = Map<String, LibraryPriceOverride>.of(state.priceOverrides);
    next[item.id] = (next[item.id] ?? const LibraryPriceOverride()).copyWith(
      salePrice: value,
    );
    state = state.copyWith(priceOverrides: next);
  }

  Future<ImportItemsResult?> importSelected() async {
    if (state.selected.isEmpty || state.isImporting) return null;

    final toImport = state.selected.values.toList();
    state = state.copyWith(
      isImporting: true,
      importCompleted: 0,
      importTotal: toImport.length,
      clearError: true,
    );

    var successCount = 0;
    var skippedCount = 0;
    final errors = <String>[];
    final importedIds = <String>{};

    try {
      await ref.read(inventoryItemsProvider.future);
      final existingNames = {
        for (final item in ref.read(inventoryItemListProvider))
          item.name.trim().toLowerCase(),
      };
      final units = await _loadUnits();
      final categoryIds = <String, String?>{};
      final itemsNotifier = ref.read(inventoryItemsProvider.notifier);

      for (var i = 0; i < toImport.length; i++) {
        final item = toImport[i];
        state = state.copyWith(importCompleted: i);

        final normalizedName = Validators.normalizeMasterName(item.name);
        if (existingNames.contains(normalizedName.toLowerCase())) {
          skippedCount++;
          importedIds.add(item.id);
          continue;
        }

        try {
          final categoryId = categoryIds.containsKey(item.category)
              ? categoryIds[item.category]
              : categoryIds[item.category] = await _ensureCategory(
                  item.category,
                );
          final unit = _resolveUnit(item.baseUnit, units);
          await itemsNotifier.addItemFromForm(
            AddItemFormState(
              itemName: normalizedName,
              hsn: item.hsnCode ?? '',
              baseUnitId: unit.id,
              categoryId: categoryId,
              mrp: state.mrpFor(item) ?? 0,
              salePrice: state.salePriceFor(item),
              taxRate: _taxLabel(item.taxRate),
            ),
          );
          existingNames.add(normalizedName.toLowerCase());
          importedIds.add(item.id);
          successCount++;
        } on Object catch (error) {
          errors.add('${item.name}: ${InventoryErrorMapper.messageFor(error)}');
        }
      }

      final remaining = Map<String, LibraryItem>.of(state.selected)
        ..removeWhere((id, _) => importedIds.contains(id));
      final remainingOverrides =
          Map<String, LibraryPriceOverride>.of(state.priceOverrides)
            ..removeWhere((id, _) => importedIds.contains(id));
      state = state.copyWith(
        isImporting: false,
        importCompleted: toImport.length,
        selected: remaining,
        priceOverrides: remainingOverrides,
      );
      return ImportItemsResult(
        successCount: successCount,
        failedCount: errors.length,
        skippedCount: skippedCount,
        errors: errors,
      );
    } on Object catch (error) {
      state = state.copyWith(
        isImporting: false,
        error: InventoryErrorMapper.messageFor(error),
      );
      rethrow;
    }
  }

  Future<String?> _ensureCategory(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;

    final existing = await ref.read(inventoryCategoriesProvider.future);
    for (final category in existing) {
      if (!category.isUncategorized &&
          category.name.trim().toLowerCase() == trimmed.toLowerCase()) {
        return category.id;
      }
    }

    final result = await ref
        .read(inventoryCategoriesProvider.notifier)
        .addCategory(trimmed);
    return result.category?.id;
  }

  Future<List<InventoryUnit>> _loadUnits() async {
    ref.read(unitBackendSearchProvider.notifier).query = '';
    await ref.read(inventoryUnitsProvider.notifier).refresh(searchQuery: '');
    final units = await ref.read(inventoryUnitsProvider.future);
    if (units.isNotEmpty) return units;

    final created = await ref
        .read(inventoryUnitsProvider.notifier)
        .addUnit(fullName: 'Pieces', shortName: 'PCS');
    if (created.unit != null) return [created.unit!];
    return ref.read(inventoryUnitsProvider.future);
  }

  static InventoryUnit _resolveUnit(String label, List<InventoryUnit> units) {
    final normalized = label.trim().toLowerCase();
    for (final unit in units) {
      if (unit.shortName.toLowerCase() == normalized ||
          unit.fullName.toLowerCase() == normalized) {
        return unit;
      }
    }
    final aliases = switch (normalized) {
      'pkt' || 'pack' || 'packet' => const ['pkt', 'pack', 'pcs'],
      'strip' || 'bottle' => const ['pcs', 'piece'],
      'ltr' || 'litre' || 'liter' => const ['ltr', 'litre', 'liter'],
      _ => const ['pcs'],
    };
    for (final alias in aliases) {
      for (final unit in units) {
        if (unit.shortName.toLowerCase() == alias ||
            unit.fullName.toLowerCase().startsWith(alias)) {
          return unit;
        }
      }
    }
    return units.first;
  }

  static String _taxLabel(double? percent) {
    if (percent == null) return 'None';
    if (percent == percent.roundToDouble()) {
      return 'GST @ ${percent.toInt()}%';
    }
    return 'GST @ $percent%';
  }
}
