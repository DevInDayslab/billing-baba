# Bulk Update Items Columns Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans.

**Goal:** Bulk Update Items edits the Add Item fields in a horizontally scrolling grid with pinned item name.

**Spec:** docs/superpowers/specs/2026-12-12-bulk-update-columns-design.md

**Tech Stack:** Flutter, Riverpod.

## Global Constraints
- Only changed cells are saved; untouched custom fields, price tiers, rack and shelf survive.
- No commits (the branch holds other uncommitted work).
- Additional cess and online store description are excluded: Add Item does not persist them.

## Review Focus
- Wholesale price cleared: only the wholesale tier is removed.
- Rack edited alone keeps shelf; capacity edited alone keeps rack.
- A discount cleared removes its stored key.
- Sale price changed on a tax-inclusive item refreshes the stored inclusive rate.
- Tier prices still loading: wholesale cell is not editable as blank-over-existing.

### Task 1: Row draft carries the new fields
Files: `features/inventory/models/bulk_item_row_draft.dart`, `models/item_model.dart` (`customFieldSlots`), `models/mappers/item_mapper.dart`; test `test/features/inventory/bulk_item_row_draft_test.dart`.

Produces:
- `BulkItemRowDraft.fromItem(InventoryItem item, {double? wholesalePrice})`
- `buildUpdateRequest({required String? defaultGodownId, Map<String,String>? existingCustomFields, String? existingRack, String? existingShelf})`
- `bool needsItemDetail`, `bool wholesalePriceChanged`, `bool needsExistingLocation`
- `Map<String,double> tierPricesAfter(Map<String,double> existing)`

- [ ] Write failing tests for: no change -> null request; each Review Focus line; unit/brand/subcategory clear flags.
- [ ] `flutter test test/features/inventory/bulk_item_row_draft_test.dart` fails.
- [ ] Implement.
- [ ] Tests pass.

### Task 2: Service saves them
Files: `application/inventory_service.dart` (`bulkUpdateItemRows`).
- [ ] Fetch detail only when `needsItemDetail`; read default-godown location when `needsExistingLocation`; after `updateItem`, call `replaceItemTierPrices` when `wholesalePriceChanged`.
- [ ] `flutter analyze` clean for touched files.

### Task 3: Grid layout and columns
Files: split `bulk_update_items_grid_panel.dart` into panel, `bulk_update_grid.dart` (scrolling grid), `bulk_update_columns.dart`, `bulk_update_column_filters.dart`; test `test/features/inventory/bulk_update_grid_test.dart`.
- [ ] Failing widget tests: name stays put while other columns scroll; hidden-by-settings column absent; services omit stock and wholesale columns.
- [ ] Implement: fixed widths, checkbox/#/name pinned, shared horizontal controller with visible scrollbar, header and rows aligned; visibility from `itemSettings.addItemVisibility`, `wholesalePrice`, `itemUnits`, `itemCategory`, `hsnSacCode`, `stockMaintenance`.
- [ ] Tests, analyze, existing inventory tests pass.
