# Expiry Tracking + "Expiring Soon" Dashboard Widget Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Capture expiry dates on incoming stock, track units per batch, and show expiring stock on the dashboard, all behind one business-wide setting.

**Architecture:** Batches are a *derived projection*, not a stored table. Purchase lines (and item opening batches) carry batch no./mfg/exp; sale lines persist the batch allocation chosen at sale time (`batch_allocations` JSON). A pure-Dart ledger folds these into per-batch remaining quantity, so edits, deletes and returns are reversed by recomputation instead of stateful undo. Only line columns sync; no new Postgres table.

**Tech Stack:** Flutter/Dart (Drift SQLite, Riverpod, go_router), Bun + Drizzle/Postgres API, `flutter test`, `bun test`.

**Spec:** `docs/superpowers/specs/2026-12-07-expiry-tracking-design.md` (this plan changes its section 2: `stock_batches` is a derived local projection, not a synced table, because stock levels are already derived per device and a second synced source of truth would drift).

## Global Constraints

- Setting lives in `business_settings.client_preferences` under key `expiryTracking`: `{ "enabled": bool, "warnDays": int }`. Defaults: `enabled=false`, `warnDays=30`. Off means no UI change anywhere.
- Red threshold fixed at 7 days. Warning window = `warnDays`. Expired = expiry date before today. Expiry today is NOT expired (0 days left).
- Expiry is date-only. `mm/yy` input means the last day of that month.
- Selling expired stock warns, never blocks.
- Batches without an expiry never appear in expiring lists.
- Allocation default is earliest expiry first (FEFO), nulls last. A batch named on the line wins.
- Widget shows top 3 rows, expired first, then soonest expiry.
- Drift schema version goes 39 → 40. API migration is `0109_*.sql`.
- Widget label: "Expiring Soon". Empty state: "Nothing expiring soon".
- Tests: client `cd apps/client && flutter test <path>`; API `cd apps/api && bun test <path>`. Stage only the files each task names (the working tree already has unrelated uncommitted changes).

## Review Focus

1. Batch sold out (qty 0) or oversold (qty < 0) must not show as expiring.
2. Expiry exactly today, and `mm/yy` expiry on the last day of the month, must classify correctly (not expired / expired the day after).
3. Editing, deleting or cancelling a finalized sale/purchase, and sale/purchase returns, must restore batch quantity exactly.
4. Sale quantity larger than all batches: batches go to 0, remainder is left unassigned, nothing throws.
5. Draft documents and legacy lines with no allocation must be ignored by the ledger; same batch no. in two godowns must stay separate.

---

### Task 1: Pure batch ledger (domain)

**Files:**
- Create: `apps/client/lib/features/inventory/domain/expiry_batch_ledger.dart`
- Test: `apps/client/test/features/inventory/expiry_batch_ledger_test.dart`

**Interfaces:**
- Produces:
  - `class BatchIdentity { final String itemId, godownId; final String batchNo; final DateTime? mfgDate, expDate; String get key; }` — `key` = `itemId|godownId|batchNo|yyyy-MM-dd or ''`.
  - `class BatchMovement { final BatchIdentity batch; final double qtyDelta; }`
  - `class StockBatch { final BatchIdentity identity; final double qtyRemaining; }`
  - `class BatchAllocation { final String batchNo; final DateTime? mfgDate, expDate; final double qty; Map<String,dynamic> toJson(); static List<BatchAllocation> listFromJson(String? raw); static String? listToJson(List<BatchAllocation>); }`
  - `List<StockBatch> foldBatches(Iterable<BatchMovement> movements)` — sums per `key`, drops batches whose remaining is ≤ 0.0001.
  - `List<BatchAllocation> allocateFefo({required List<StockBatch> available, required String itemId, required String godownId, required double qty, String? preferredBatchNo})`
  - `DateTime? parseExpiry(String raw)` — accepts `yyyy-MM-dd`, `dd/MM/yy`, `MM/yy` (last day of month); null if invalid.
  - `enum ExpiryStatus { expired, critical, warning, ok, none }` and `ExpiryStatus classifyExpiry({DateTime? expDate, required DateTime today, required int warnDays})`; `int? daysLeft(DateTime? expDate, DateTime today)` (negative when expired).

- [ ] **Step 1: Write failing tests** covering: `foldBatches` sums purchases and subtracts sales per key and drops sold-out/oversold; same `batchNo` in two godowns stays separate; `allocateFefo` takes earliest expiry first with null-expiry last, honours `preferredBatchNo` first then falls back to FEFO for the rest, returns allocations summing to less than `qty` when stock is short (no throw); `parseExpiry('02/27')` == 2027-02-28 and `'02/28'` leap-aware 2028-02-29; `classifyExpiry` with today 2026-12-07, warnDays 30: 2026-12-06 → expired, 2026-12-07 → critical, 2026-12-14 → critical, 2026-12-15 → warning, 2027-01-06 → warning, 2027-01-07 → ok, null → none; `BatchAllocation` JSON round-trips and `listFromJson(null/''/'garbage')` returns `[]`.
- [ ] **Step 2: Run** `flutter test test/features/inventory/expiry_batch_ledger_test.dart` — expect FAIL (file missing).
- [ ] **Step 3: Implement** the interfaces above in `expiry_batch_ledger.dart` (pure Dart, no Drift/Flutter imports). Compare dates on date-only values (strip time) to avoid timezone drift.
- [ ] **Step 4: Run** the test — expect PASS.
- [ ] **Step 5: Commit** `git add` the two files; message `feat(inventory): pure expiry batch ledger`.

### Task 2: Business-wide setting

**Files:**
- Create: `apps/client/lib/features/settings/models/expiry_tracking_settings.dart`, `apps/client/lib/features/settings/application/expiry_tracking_provider.dart`
- Modify: the Settings items section screen (find via `grep -rn "Items" apps/client/lib/features/settings/presentation`; add the switch + warn-days field there, desktop and mobile)
- Test: `apps/client/test/features/settings/expiry_tracking_settings_test.dart`

**Interfaces:**
- Consumes: `BusinessClientPreferencesSync.pushPreference(String key, Map<String,dynamic> value)`; `BusinessSettingsLocalSource.getByBusinessId`.
- Produces:
  - `class ExpiryTrackingSettings { final bool enabled; final int warnDays; static const defaults; factory fromJson(Map?); Map<String,dynamic> toJson(); copyWith }` — `warnDays` clamped to 1–365, invalid/missing → 30.
  - Riverpod `expiryTrackingProvider` (`AsyncNotifier<ExpiryTrackingSettings>`) with `setEnabled(bool)` and `setWarnDays(int)`; reads from `client_preferences['expiryTracking']`, writes via `pushPreference('expiryTracking', ...)`.

- [ ] **Step 1: Write failing tests**: `fromJson(null)` → disabled/30; `fromJson({'enabled':true,'warnDays':0})` → warnDays 30; `warnDays:9999` → 365; `toJson`/`fromJson` round-trip; provider reads a seeded `clientPreferences` JSON and `setEnabled(true)` writes it back (use in-memory `AppDatabase(NativeDatabase.memory())` like `inventory_document_stock_applier_test.dart`).
- [ ] **Step 2: Run** — expect FAIL.
- [ ] **Step 3: Implement** the model, provider, and the settings UI ("Track expiry dates" switch; "Warn me N days before expiry" numeric field, visible only when on). Copy: exactly those two labels.
- [ ] **Step 4: Run** tests — PASS. Then `flutter analyze` on touched files — no issues.
- [ ] **Step 5: Commit** `feat(settings): business-wide expiry tracking setting`.

### Task 3: Local schema — line columns (Drift v40)

**Files:**
- Modify: `apps/client/lib/core/database/tables/purchase_document_tables.dart` (add nullable text `batchNo`, `expDate`, `mfgDate` to `PurchaseDocumentLinesLocal`), `apps/client/lib/core/database/tables/sales_document_tables.dart` (add nullable text `batchAllocations` to `SalesDocumentLinesLocal`), `apps/client/lib/core/database/database.dart` (bump `currentSchemaVersion` to 40; add `if (from < 40)` block using `_addColumnIfMissing` for the four columns)
- Regenerate: `cd apps/client && dart run build_runner build --delete-conflicting-outputs`
- Modify: `purchase_local_data_source.dart` and `sales_local_data_source.dart` read/write paths so the new columns round-trip through `replaceLines` and line fetch; extend the purchase/sales line DTO/model classes (`PurchaseLineItem`, `SaleLineItem`, line DTOs/mappers) with `batchNo/expDate/mfgDate` (purchase) and `batchAllocations` (sale) and their JSON keys `batch_no`, `exp_date`, `mfg_date`, `batch_allocations`.
- Test: `apps/client/test/features/purchases/purchase_line_batch_columns_test.dart`

**Interfaces:**
- Produces: purchase lines expose `batchNo`, `expDate`, `mfgDate` (String?, ISO date); sale lines expose `batchAllocations` (String? JSON written with `BatchAllocation.listToJson`). Both survive local write → read and the sync payload mapping (`sales_document_sync.dart` and the purchase equivalent).

- [ ] **Step 1: Write failing test**: write a purchase line with batch/exp/mfg and a sale line with allocations through the local sources, read back, assert equal; plus a migration test that opens a v39 database file (build via `NativeDatabase.memory` with `schemaVersion 39` setup like existing migration tests, grep `test/core` for the pattern) and upgrades to 40 without data loss.
- [ ] **Step 2: Run** — FAIL.
- [ ] **Step 3: Implement** tables, migration, codegen, and data-source/model plumbing.
- [ ] **Step 4: Run** the new test plus `flutter test test/features/purchases test/features/sales` — PASS (no regressions).
- [ ] **Step 5: Commit** schema, generated `database.g.dart`, sources and models: `feat(db): batch columns on purchase lines, allocations on sale lines`.

### Task 4: API — accept and return the new line fields

**Files:**
- Create: `apps/api/drizzle/migrations/0109_expiry_line_columns.sql` (generate via `bun run db:generate` after editing schema; verify the SQL adds `batch_no`, `exp_date`, `mfg_date` text columns to `purchase_document_lines` and `batch_allocations` text to `sales_document_lines`)
- Modify: `apps/api/src/db/schema/purchases/tables.ts`, `apps/api/src/db/schema/sales/tables.ts`, `apps/api/src/modules/sync/apply/row-entities.ts` (add `'batchNo','expDate','mfgDate'` to `purchase_document_lines.allowedColumns`; `'batchAllocations'` to the sales line entity), purchase/sales line serializers in `row-serializers.ts`, and the OpenAPI shapes if lines are documented there.
- Test: `apps/api/tests/unit/sync/expiry-line-columns.test.ts`

**Interfaces:**
- Consumes: Task 3 JSON keys.
- Produces: push of a purchase line with `batch_no/exp_date/mfg_date` and a sales line with `batch_allocations` is persisted and returned on pull.

- [ ] **Step 1: Write failing test** following the pattern of existing sync apply unit tests (`ls apps/api/tests/unit` to find the closest, e.g. line-details/row-applier): applying a purchase line row with the three fields keeps them; applying a sales line with `batchAllocations` keeps it; unknown columns are still rejected.
- [ ] **Step 2: Run** `bun test tests/unit/sync/expiry-line-columns.test.ts` — FAIL.
- [ ] **Step 3: Implement** schema columns, allowed columns, serializers; generate and review the migration.
- [ ] **Step 4: Run** the new test and `bun test tests/unit` — PASS.
- [ ] **Step 5: Commit** `feat(api): sync batch and expiry line columns`.

### Task 5: Capture expiry on purchase lines

**Files:**
- Modify: `apps/client/lib/features/purchases/models/purchase_bill_form_model.dart` (`PurchaseLineItem`: `batchNo`, `expDate`, `mfgDate`), the purchase form provider(s) under `features/purchases/application/`, `purchase_line_items_table.dart` (desktop) and the mobile purchase line edit sheet (`shared/widgets/mobile/forms/mobile_document_line_edit_sheet.dart`): add "Batch No." and "Exp. Date" columns/fields, visible only when `expiryTrackingProvider.enabled`; date input honours `ItemFieldCatalog.parseBatchDate` and `parseExpiry`.
- Test: `apps/client/test/features/purchases/purchase_expiry_capture_test.dart`

**Interfaces:**
- Consumes: Task 2 provider, Task 3 line fields, Task 1 `parseExpiry`.
- Produces: a saved purchase bill's lines carry `batchNo/expDate/mfgDate`.

- [ ] **Step 1: Write failing tests**: with setting on, form-provider mapping of a line with batch `B1`, expiry `03/27` persists `expDate = 2027-03-31`; with setting off the columns are absent from the visible column list and saved values stay null; a widget test pumps the desktop line table with setting on/off and asserts the "Exp. Date" header appears only when on.
- [ ] **Step 2: Run** — FAIL.
- [ ] **Step 3: Implement** model fields, provider mapping into local lines and DTO, UI columns/fields.
- [ ] **Step 4: Run** purchases tests — PASS.
- [ ] **Step 5: Commit** `feat(purchases): capture batch and expiry on purchase lines`.

### Task 6: Ledger data source (assemble movements from the database)

**Files:**
- Create: `apps/client/lib/features/inventory/data/stock_batch_local_data_source.dart`
- Test: `apps/client/test/features/inventory/stock_batch_local_data_source_test.dart`

**Interfaces:**
- Consumes: Task 1 types; Task 3 columns; `ItemInventoryTrackingCodec.openingBatchesFrom`; the document-type → direction mapping in `InventoryDocumentStockApplier` (`_saleMovementType`, `_purchaseMovementType`; make them package-visible static helpers rather than duplicating).
- Produces: `class StockBatchLocalDataSource { StockBatchLocalDataSource(AppDatabase db, GodownLocalSource godowns); Future<List<StockBatch>> loadBatches({required String businessId, String? itemId, String? godownId}); Future<List<BatchMovement>> movementsForBusiness(String businessId); }`

Rules `movementsForBusiness` must implement: only `status == 'finalized'` and not deleted documents; purchase_bill lines with `expDate` or `batchNo` → `+qty`; purchase_return lines with batch → `−qty`; sale types (`tax_invoice`, `bill_of_supply`, `normal_invoice`, `pos`) lines → `−alloc.qty` per allocation; `sales_return` lines with allocations → `+alloc.qty`; lines with no batch/allocation ignored; godown = document godown, else default godown (same resolution as the applier); opening batches from item `custom_fields` → `+openingQty` in the default godown.

- [ ] **Step 1: Write failing tests** using in-memory DB: (a) purchase of 10 with exp, sale allocating 4 → remaining 6; (b) the sale document flipped to `draft`/soft-deleted → remaining back to 10; (c) sales_return allocating 2 → 8; (d) purchase_return of 3 → 7; (e) draft purchase ignored; (f) legacy sale line with null allocations ignored; (g) same batch no. in two godowns separate; (h) opening batch row counted once.
- [ ] **Step 2: Run** — FAIL.
- [ ] **Step 3: Implement** querying lines per document type through the existing local sources and folding with `foldBatches`.
- [ ] **Step 4: Run** — PASS.
- [ ] **Step 5: Commit** `feat(inventory): derive stock batches from documents`.

### Task 7: Sale-side batch allocation and warning

**Files:**
- Modify: `apps/client/lib/features/sales/application/sales_service.dart` and `sales_invoice_command_repository.dart` (on finalize, when setting is on and item has batches: build `batchAllocations` per line via `allocateFefo` using `StockBatchLocalDataSource.loadBatches`, honouring a user-picked `batchNo`; skip when setting off), `sales_return_command_repository.dart` (copy the original invoice line's allocations onto the return line, scaled to returned qty), sale line tables (desktop/mobile): turn the existing Batch No. cell into a picker listing available batches (`batchNo · exp · qty`), and show an inline warning chip "Expired" on selecting a batch with `classifyExpiry == expired`.
- Test: `apps/client/test/features/sales/sale_batch_allocation_test.dart`

**Interfaces:**
- Consumes: Tasks 1, 3, 6, 2. Produces: finalized sale lines persist `batchAllocations` JSON; credit-note lines persist inverse-eligible allocations.

- [ ] **Step 1: Write failing tests**: finalizing a sale of 8 against batches (A exp 2027-01, 5 units; B exp 2027-06, 10 units) stores allocations A:5, B:3; picked batch B stores B:8; qty 20 with 15 available stores A:5, B:10 and does not throw; setting off stores null allocations; a return of 2 against that invoice stores allocations summing to 2 taken from the original allocations; after finalize, `loadBatches` shows A gone, B 7.
- [ ] **Step 2: Run** — FAIL.
- [ ] **Step 3: Implement** allocation at finalize (idempotent: re-finalizing/editing recomputes allocation against batches *excluding the document's own prior consumption*), return mapping, picker UI and expired warning.
- [ ] **Step 4: Run** sales + inventory tests — PASS.
- [ ] **Step 5: Commit** `feat(sales): allocate stock batches on sale and returns`.

### Task 8: Dashboard "Expiring Soon" card

**Files:**
- Modify: `apps/client/lib/features/dashboard/models/dashboard_side_widget.dart` (add `expiringSoon`, label "Expiring Soon"), `dashboard_model.dart` (`DashboardExpiringItemModel { itemId, itemName, batchNo, qty, expDate, daysLeft, status }`; `DashboardInventoryModel` gains `expiringItems`, `expiringCount`, default empty/0), `application/local_business_metrics_service.dart` (`Future<List<DashboardExpiringItemModel>> expiringPreview(...)` and count using `StockBatchLocalDataSource` + settings `warnDays`), `models/dashboard_model_merger.dart`, `dashboard_side_widget_column.dart` (`_buildWidget` case; hide when setting off), `dashboard_side_widget_cards.dart` (`DashboardExpiringSoonSideWidget`, colours: red = expired/critical, amber = warning, matching `DashboardColors`), `dashboard_widget_picker.dart` (label + subtitle "View Expiring Stock"), `dashboard_navigation.dart` (`openSideWidget` case → route from Task 9), `dashboard_widget_preferences_provider.dart` (default list unchanged; new widget off by default).
- Test: `apps/client/test/features/dashboard/expiring_soon_test.dart`

**Interfaces:**
- Consumes: Tasks 1, 2, 6. Produces: `DashboardInventoryModel.expiringItems` sorted expired-first then soonest; at most 5 in the model, card shows 3.

- [ ] **Step 1: Write failing tests**: metrics preview with seeded batches returns expired first, then ascending expiry, excludes batches beyond `warnDays`, excludes null expiry and qty ≤ 0; merger keeps existing low-stock behaviour and defaults expiring to empty when remote has none; widget test: card shows "Nothing expiring soon" when empty, renders item/batch/qty/"5d left"/"expired 3d ago" rows, renders nothing when setting off; `DashboardSideWidget.fromId('expiringSoon')` resolves.
- [ ] **Step 2: Run** — FAIL.
- [ ] **Step 3: Implement** as listed.
- [ ] **Step 4: Run** `flutter test test/features/dashboard` — PASS, including the existing three files.
- [ ] **Step 5: Commit** `feat(dashboard): Expiring Soon side widget`.

### Task 9: Expiring Stock report

**Files:**
- Create: `apps/client/lib/features/reports/presentation/desktop/widgets/item_stock/expiring_stock_report_content.dart`, plus data model `ExpiringStockReportData` in `reports/models/report_models.dart`
- Modify: `local_business_metrics_service.dart` (`Future<ExpiringStockReportData?> buildExpiringStock(ReportQuery)`), the report registry/routes the Low Stock report uses (mirror every place `low_stock_summary` / `buildLowStock` is registered: `phase1_report_providers.dart`, `reports_repository.dart`, `report_content_panel.dart`, mobile registry), and `dashboard_navigation.dart`.
- Test: `apps/client/test/features/reports/expiring_stock_report_test.dart`

**Interfaces:**
- Consumes: Tasks 1, 6. Produces: report rows `{itemName, batchNo, godown, qty, expDate, daysLeft, status}` with filters Expired / ≤7 days / within warning window / All with expiry.

- [ ] **Step 1: Write failing tests**: `buildExpiringStock` returns rows per filter; exclusions as in Task 8; CSV/export helper (mirror `low_stock_export.dart`) outputs the same rows.
- [ ] **Step 2: Run** — FAIL.
- [ ] **Step 3: Implement** by cloning the Low Stock report wiring.
- [ ] **Step 4: Run** `flutter test test/features/reports` — PASS.
- [ ] **Step 5: Commit** `feat(reports): expiring stock report`.

### Task 10: Hardening and end-to-end verification

**Files:**
- Test: `apps/client/test/features/inventory/expiry_end_to_end_test.dart`
- Modify: whatever the checks below expose.

- [ ] **Step 1: Write an end-to-end test** (in-memory DB): enable setting; purchase 10 with exp in 5 days; sell 4 (FEFO); metrics preview shows 6 units, critical; return 1 → 7; delete the sale → 10; disable setting → dashboard model has no expiring card data and purchase/sale columns hidden; stored batch data is retained after disabling.
- [ ] **Step 2: Run** it — fix any failures in the owning task's code.
- [ ] **Step 3: Run the full verification**: `cd apps/client && flutter analyze && flutter test`; `cd apps/api && bun test tests/unit`. Expected: no analyzer issues, all tests pass. Report any pre-existing failures separately with output.
- [ ] **Step 4: Manual check** (use the `run` skill): launch desktop app, enable the setting, add a purchase with an expiry, confirm the card, the picker entry, the report, and that everything disappears when the setting is off.
- [ ] **Step 5: Commit** `test(inventory): expiry tracking end-to-end`.
