import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'sale_screen_ui_state_provider.g.dart';

class SaleScreenTabUiState {
  const SaleScreenTabUiState({
    this.searchText = '',
    this.categoryId,
    this.highlightIndex = 0,
    this.selectedReturnInvoiceId,
    this.returnBrowseDate,
    this.returnInvoiceSearch = '',
  });

  final String searchText;
  final String? categoryId;
  final int highlightIndex;
  final String? selectedReturnInvoiceId;
  final DateTime? returnBrowseDate;
  final String returnInvoiceSearch;

  SaleScreenTabUiState copyWith({
    String? searchText,
    String? categoryId,
    int? highlightIndex,
    bool clearCategoryId = false,
    String? selectedReturnInvoiceId,
    bool clearSelectedReturnInvoiceId = false,
    DateTime? returnBrowseDate,
    bool clearReturnBrowseDate = false,
    String? returnInvoiceSearch,
  }) {
    return SaleScreenTabUiState(
      searchText: searchText ?? this.searchText,
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      highlightIndex: highlightIndex ?? this.highlightIndex,
      selectedReturnInvoiceId: clearSelectedReturnInvoiceId
          ? null
          : (selectedReturnInvoiceId ?? this.selectedReturnInvoiceId),
      returnBrowseDate: clearReturnBrowseDate
          ? null
          : (returnBrowseDate ?? this.returnBrowseDate),
      returnInvoiceSearch: returnInvoiceSearch ?? this.returnInvoiceSearch,
    );
  }
}

/// Per POS-tab product pane state (search, category filter) across minimize/restore.
@Riverpod(keepAlive: true)
class SaleScreenUiState extends _$SaleScreenUiState {
  @override
  Map<String, SaleScreenTabUiState> build() => const {};

  SaleScreenTabUiState uiFor(String sessionKey) =>
      state[sessionKey] ?? const SaleScreenTabUiState();

  void save(String sessionKey, SaleScreenTabUiState ui) {
    state = {...state, sessionKey: ui};
  }

  void patch(
    String sessionKey,
    SaleScreenTabUiState Function(SaleScreenTabUiState) update,
  ) {
    final current = uiFor(sessionKey);
    state = {...state, sessionKey: update(current)};
  }

  void clearAll() => state = const {};
}
