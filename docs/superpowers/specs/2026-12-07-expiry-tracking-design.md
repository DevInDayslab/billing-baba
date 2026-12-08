# Expiry tracking and "Expiring Soon" dashboard widget — design

Status: DRAFT, awaiting approval. Date: 2026-12-07.

## Intent

Shops that sell perishable goods (medicine, food, cosmetics) need to know which stock is about to expire, and how many units. Today expiry is only a free-text-ish field on sale lines and on opening-stock batches. Purchases cannot record it, and stock is tracked per item and godown, not per batch.

The user wants:
1. Expiry date captured when stock comes in.
2. An optional, business-wide switch in settings to turn this on or off.
3. A dashboard right-column widget showing expiring stock, next to Low Stock.

## Goals

- One business-wide setting, "Track expiry dates", plus "Warn N days before expiry" (default 30). Off by default.
- A real batch ledger: how many units of item X in batch B expire on date D, per godown.
- Batches are created by purchases (including purchase-side stock-in) and by item opening stock.
- Sales deduct from batches. The line's chosen batch is used if there is one, otherwise earliest expiry first (FEFO).
- Sale returns, purchase returns, edits and deletes reverse their batch effects.
- Dashboard "Expiring Soon" card (red = expired or within 7 days, amber = within the warning window) and a "See More" report.
- Works offline-first and syncs like other inventory data.

## Non-goals

- Serial-number tracking changes.
- Per-batch pricing and MRP changes beyond what already exists.
- Automatic notifications and push alerts for expiry (possible follow-up; a notification type already exists for low stock).
- Blocking sales of expired stock (v1 shows a warning only; see Open calls).

## Anti-goals

- Existing businesses with the switch off must see no change in screens, speed or data.
- Batch quantities must never drift from item stock. If they do, the item total stays authoritative.

## Constraints from the existing code

- Stock is applied as movements when documents finalize: `InventoryDocumentStockApplier` writes `inventory_movements_local` and updates `stock_levels_local` (per item + godown). Batch deduction hooks in beside this.
- Purchase lines (`purchase_document_lines_local`) have no batch or expiry columns. Sale lines already have `batch_no`, `exp_date`, `mfg_date`.
- Opening batches are JSON inside `items.custom_fields` (`ItemInventoryTrackingCodec`). These must be migrated into the ledger.
- Drift schema is at version 39. Every new table or column needs a migration step and a Postgres migration in `apps/api` plus sync entity registration (`row-entities.ts`, `sync.types.ts`, sync permissions).
- Per-item batch toggles already exist in `ItemVyaparExtension` (`batchExpDateEnabled` etc.). They stay, but the business-wide switch drives them.
- Business-wide settings live in `business_settings_local` (`clientPreferences` JSON for per-module blobs, synced via `business_client_preferences_sync.dart`).
- Dashboard side widgets are an enum (`DashboardSideWidget`) with saved preferences, a picker, and a `switch` in `dashboard_side_widget_column.dart`.

## Approaches considered

- **A. Light.** Add an expiry column to purchase lines, keep opening-stock JSON, and list items by earliest recorded expiry. Cheap, but cannot give units per expiry date, and keeps showing batches that have sold out.
- **B. Batch ledger (chosen by the user).** New `stock_batches` table maintained alongside stock movements. Gives accurate "N units expire in X days". Larger change: schema, sync, sale, purchase and return flows, migration.
- **C. Hybrid.** A now, B later. Rejected: the user chose B directly.

## Design

### 1. Setting

Stored in the business client-preferences blob: `expiryTracking: { enabled: bool, warnDays: int }`. Defaults: `enabled=false`, `warnDays=30`. UI: Settings, Items section, a switch and a number field. Turning it on sets the per-item batch expiry flags on for items that opt in; turning it off hides expiry UI and the dashboard card. Data is kept, not deleted.

### 2. Data model

> **Revised during planning (2026-12-07):** `stock_batches` is NOT a stored or synced table. It is a projection computed on each device from purchase-line batch/expiry columns, item opening batches, and a `batch_allocations` JSON on sale lines. This matches how stock levels are already derived per device, makes edits/deletes/returns self-correcting, and needs no new Postgres table. The sync and API change is limited to new line columns. Manual stock adjustments with an expiry are deferred to a follow-up. See `docs/superpowers/plans/2026-12-07-expiry-tracking.md`.

(Original text below, superseded where it conflicts with the note above.)

New table `stock_batches` (local Drift + Postgres + sync entity):
`id, business_id, item_id, godown_id, batch_no (nullable), mfg_date, exp_date (nullable), qty_remaining, qty_received, source_document_id, source_document_type, created_at, updated_at, sync_version, is_deleted, device_id`.

New column `batch_id` on `purchase_document_lines_local` and `exp_date`, `mfg_date`, `batch_no` on purchase lines (mirroring sale lines). Sale lines gain `batch_id` (optional, set when the user picks a batch or FEFO assigns one).

A `batch_movements` record is not a separate table in v1. Reversal logic uses the document line (`batch_id`, quantity) so each document line deducts or restores exactly what it took.

### 3. Flows

- **Purchase finalize:** each line with an expiry (or batch no.) creates or tops up a batch, `qty_remaining += qty`. Lines without expiry while the setting is on create a batch with no expiry (never shown as expiring).
- **Sale finalize:** if the line names a batch, deduct from it. If not, deduct FEFO across batches of that item and godown (nulls last), and record the resulting `batch_id`s on the line (split into multiple allocations if one batch is not enough). If batches hold less than the sale quantity, the remainder is simply not tied to a batch (item stock still goes negative or follows existing rules).
- **Returns, cancel, edit, delete:** restore or re-deduct using the stored batch allocation.
- **Stock adjustments:** manual adjustments with an expiry create or change a batch; without one they do not touch batches.
- **Opening stock:** on first enabling (and on item save), opening batches from `custom_fields` are converted to ledger rows once, flagged so they are not duplicated.
- **Existing stock when switching on:** item stock not covered by any batch is shown as "no expiry recorded" and ignored by the widget.

### 4. Dashboard

- Add `expiringSoon` to `DashboardSideWidget`, label "Expiring Soon", with its own card in `dashboard_side_widget_cards.dart` and a case in `_buildWidget`.
- Data: `DashboardInventoryModel` gains `expiringItems` and `expiringCount`, built in `LocalBusinessMetricsService` from `stock_batches` where `qty_remaining > 0 AND exp_date <= today + warnDays`, ordered by expiry. Expired batches sort first. Card shows top 3: item name, batch, qty, days left (or "expired N days ago").
- Card hidden entirely when the setting is off. Empty state: "Nothing expiring soon".
- "See More" opens a new Expiring Stock report (list with filters: expired, within 7 days, within warning window), modelled on the existing Low Stock report.
- Tapping a row opens the item.

### 5. Screens touched

Add-item opening stock (already has expiry), purchase bill line table (new Exp. Date and Batch No. columns, shown only when the setting is on), sale line batch picker (dropdown of available batches with expiry and qty), settings page, dashboard column, new report, mobile purchase/sale line sheets.

### 6. API and sync

Postgres migration for `stock_batches` and the new line columns, Drizzle schema, sync entity registration and permissions, row serializer and applier, and OpenAPI shapes. Items without batches behave as today.

## Risks

- Offline multi-device: two devices selling the same batch can drive `qty_remaining` below zero. Allowed and clamped for display; reconciled against item stock.
- Editing or deleting old documents must reverse the exact allocation, so allocation per line must be persisted.
- Large scope. Recommended build order: setting, schema and sync, purchase capture, ledger and sale deduction, returns/edits, dashboard card, report.

## Open calls (my defaults, change if you disagree)

1. Selling expired stock shows a warning but does not block.
2. Warning window default is 30 days, red threshold fixed at 7 days.
3. Widget shows top 3 rows, matching Low Stock.
4. Expiry is date-only. The `mm/yy` format means last day of that month.
5. Setting is off by default; no behaviour change for existing businesses.

## Left to the builder

Exact column types and migration numbering, FEFO allocation tie-breaks, UI polish and copy, test layout.
