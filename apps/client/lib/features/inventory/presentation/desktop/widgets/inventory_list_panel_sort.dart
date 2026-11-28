import 'package:billing_baba/features/inventory/models/item_model.dart';

enum InventoryListPanelSortColumn { name, quantity }

enum InventoryListPanelSortDirection { none, ascending, descending }

class InventoryListPanelSort {
  const InventoryListPanelSort({
    this.column = InventoryListPanelSortColumn.name,
    this.direction = InventoryListPanelSortDirection.none,
  });

  final InventoryListPanelSortColumn column;
  final InventoryListPanelSortDirection direction;

  InventoryListPanelSort toggle(InventoryListPanelSortColumn target) {
    if (column == target) {
      final nextDirection = switch (direction) {
        InventoryListPanelSortDirection.none =>
          InventoryListPanelSortDirection.ascending,
        InventoryListPanelSortDirection.ascending =>
          InventoryListPanelSortDirection.descending,
        InventoryListPanelSortDirection.descending =>
          InventoryListPanelSortDirection.none,
      };
      return InventoryListPanelSort(column: target, direction: nextDirection);
    }

    return InventoryListPanelSort(
      column: target,
      direction: InventoryListPanelSortDirection.ascending,
    );
  }

  bool isSorted(InventoryListPanelSortColumn target) =>
      column == target && direction != InventoryListPanelSortDirection.none;

  bool isAscending(InventoryListPanelSortColumn target) =>
      column == target &&
      direction == InventoryListPanelSortDirection.ascending;
}

/// Client-side sort for Products/Services left list (mirrors party list columns).
List<InventoryItem> sortInventoryListPanelItems(
  List<InventoryItem> items,
  InventoryListPanelSort sort,
) {
  if (sort.direction == InventoryListPanelSortDirection.none) {
    final sorted = List<InventoryItem>.from(items)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return sorted;
  }

  final ascending = sort.isAscending(sort.column);
  final sorted = List<InventoryItem>.from(items)
    ..sort((a, b) {
      final comparison = switch (sort.column) {
        InventoryListPanelSortColumn.name => a.name.toLowerCase().compareTo(
          b.name.toLowerCase(),
        ),
        InventoryListPanelSortColumn.quantity => (a.quantity ?? 0).compareTo(
          b.quantity ?? 0,
        ),
      };
      return ascending ? comparison : -comparison;
    });
  return sorted;
}
