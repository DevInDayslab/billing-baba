# Sync command + row failure — investigation, fixes, and handoff

**Status:** Not production-verified (user still saw `failures=15` / `failures=13` after client changes on 2026-11-10 evening)  
**Branch:** `develop` (local, uncommitted)  
**Related:** [11-sync-api-contract.md](./11-sync-api-contract.md), ADR-025 in [09-decisions.md](./09-decisions.md)

This document records **what we tried**, **why**, **what the logs showed**, **all ~46 unstaged paths**, and **what could still be wrong**. Use it to resume work or to plan a smaller, committed PR.

---

## Executive summary

Billing Baba uses **hybrid sync**: draft **rows** (documents, lines, masters) then **commands** (`finalize_sale`, `finalize_purchase`, …). The production app (v1.2.9) showed **“Synchronization failed”** with many pending rows/commands and API errors such as:

- `VALIDATION_ERROR: Cannot finalize document without lines`
- `NOT_FOUND: Sales document not found` (e.g. finalize on an estimate never row-synced)
- `VALIDATION_FAILED` on `unit_definitions` (duplicate BAGS/BOTTLES)
- `VALIDATION_FAILED` on `insert into "sales_document_lines"` (bulk line push with **no items/headers in the same cycle**)

We added **`DocumentRowBackfill`**, queue hygiene, ordered multi-pass row push, command deferral, and push-error remediation. **Unit tests pass (11)**, but **end-to-end sync on the user’s Windows DB was still red** after several full restarts — so the root issue is likely **stale local queue + server state mismatch**, not only missing client logic.

---

## 1. Problem summary

| Symptom | Typical cause |
|--------|----------------|
| Command sync `failures=N` | `finalize_*` before draft **lines** exist on server |
| Row push `failures` on document lines | Lines before **items** or **headers**; missing FK; duplicate line PK |
| `DOCUMENT_ALREADY_FINALIZED` on line/header rows | Queue re-enqueued lines after finalize; `clearCompleted()` wiped history |
| `unit_definitions` push failures | Duplicate pending creates (BAGS/BOTTLES) vs server/local seed |
| Permanent row failures for estimates | API only row-syncs draft types listed below — jobs should be **cancelled** |
| `CircularDependencyError` on `businessListProvider` | `BusinessService._refreshInBackground` refreshed list during `businessListProvider.build` |
| `Collaborator company open failed` | `ensureCollaboratorCompanyOpened` read `authProvider` during `Auth` login (partially fixed) |

### API draft row-sync allowed types (client must match)

| Domain | `document_type` |
|--------|------------------|
| Sales | `tax_invoice`, `sales_return`, `pos` |
| Purchase | `purchase_bill`, `purchase_return` |

Estimates, delivery challans, orders, etc. are **not** row-syncable as draft headers on push (see `guardDraftDocumentRow` in API `row-entities.ts`).

---

## 2. What the runtime logs showed (2026-11-10)

Two representative sessions from terminal `13.txt`:

### Session A (~22:50)

1. Auth refresh OK; sync starts.
2. **`CircularDependencyError: businessListProvider`** from `BusinessService._refreshInBackground` (read provider while building).
3. Push batch 1: units + many lines mixed → duplicates + lines without parents.
4. Later pass accepted **POS headers** `f2f28f65…`, `ae35a8d9…` but **finalize** still failed **without lines**.
5. Commands: `finalize_purchase` `03681d6b…`, `finalize_sale` on `e18d3561…` (**estimate → NOT_FOUND**), others **without lines**.

### Session B (~22:56, after more client fixes)

1. **`Collaborator company open after login failed`** — `ref.read(authProvider)` inside auth flow (self-dependency).
2. Push 1: only **2× `unit_definitions`** → both `VALIDATION_FAILED` (unique constraint).
3. Push 2: **13 mutations, all lines** (sales + purchase + one orphan **delete** with empty payload) → all `VALIDATION_FAILED` on `insert into "sales_document_lines"`.
4. **`Sync complete (push=0, pull=0, conflicts=0, failures=15)`** then **`failures=13`** on retry — **no rows accepted** in that cycle.
5. Headers/items were **not** in those HTTP bodies → ordering/backfill did not surface creates in the same run (or local header `sync_version > 0` skipped re-enqueue while server still rejected lines).

### Document IDs mentioned in payloads (for DB forensics)

| ID | Role in logs |
|----|----------------|
| `f2f28f65-29f9-49dc-85ba-651cbe6caddc` | POS draft; header eventually accepted in earlier run; many lines |
| `ae35a8d9-167a-430b-be5b-3a643b27baa7` | POS draft; same pattern |
| `ea07aeae-8073-4b25-889e-53079234e44e` | Lines in queue (`tax_invoice`-style sale) |
| `03681d6b-a81a-4370-92ca-147a6c2f8a9a` | Purchase; `finalize_purchase` **without lines** on server |
| `e18d3561-f80c-40a6-9298-1c4b649b5460` | **Estimate**; `finalize_sale` **NOT_FOUND** |
| `f92cac34…`, `69e4cf11…` | System units BAGS / BOTTLES duplicate creates |

---

## 3. Root causes (confirmed in code + logs)

1. **Wrong push order:** Lines reached the API in batches that did not include preceding **items** and **document headers** in the same ordered push pass.
2. **Queue/backfill timing:** Early design backfilled lines *after* row push; finalize and line jobs raced.
3. **`clearCompleted()` + lost history:** Re-backfill used queue history, not Drift `sync_version`, → duplicate line jobs and redundant header updates.
4. **False local header ack:** `getHeaderSyncVersion > 0` skipped `ensureHeadersForPendingLineRows` while server still rejected line inserts (FK or duplicate), so **no header job** was pending when lines pushed.
5. **Items not on server:** 19 local items; line inserts fail with raw Postgres `VALIDATION_FAILED` when `item_id` FK missing (guard passes if header exists).
6. **Stale queue junk:** Duplicate finalize commands, duplicate row jobs per entity, invalid line IDs, orphan line **delete** with `{}` payload, estimate-related finalize/line jobs.
7. **System units:** Pending creates for BAGS/BOTTLES while server already has those names.
8. **Riverpod cycles:** Business list refresh during build; collaborator open reading auth during auth build.

**Not the main cause:** `min_client_version: 1.4.0` vs app `1.2.9` on `/sync/status` — informational; pushes still returned 200 with structured errors.

---

## 4. What we implemented (by iteration)

| # | Problem | Change |
|---|---------|--------|
| 1 | Finalize without lines | Command gating + `_enqueueMissingLines` from finalize commands |
| 2 | Stale header updates | `prepareForRowPush` **before** row push; `cancelRedundantHeaderUpdates` |
| 3 | Duplicate lines after `clearCompleted` | `getLineSyncVersion` / `getHeaderSyncVersion`; `cancelStaleDocumentRowJobs` |
| 4 | Push order | `_sortRowJobsForPush`; `_splitRowJobsForOrderedPush`; up to 3 passes |
| 5 | Unit duplicates | `remediateDuplicateUnitCreates`; cancel on duplicate push errors |
| 6 | Parent missing | `NOT_FOUND` → `resetHeaderSyncAck`; `ensureHeaderForDocument` |
| 7 | Line duplicate / item FK | `_remediateLineRowPushError` (cancel+ack / retry after item enqueue) |
| 8 | Item missing | `ensureItemsForPendingLineRows` in backfill |
| 9 | Bad queue jobs | `cancelInvalidLineRowJobs`, `cancelUnsupportedFinalizeCommands`, dedupe helpers |
| 10 | Auth | `ensureCollaboratorCompanyOpened(ref, auth: state)`; deferred `invalidate(businessListProvider)` |

### Architecture (target behavior)

```mermaid
sequenceDiagram
  participant Engine as CommandAwareSyncEngine
  participant Coord as SyncCoordinator
  participant Backfill as DocumentRowBackfill
  participant Queue as SyncQueue
  participant API as Sync API
  participant Cmd as CommandSyncRunner

  Engine->>Coord: row sync
  Coord->>Backfill: prepareForRowPush
  Backfill->>Queue: hygiene + items/headers/lines
  Coord->>API: push (masters → headers → lines)
  Coord->>API: remediate errors / retry passes
  Engine->>Cmd: command sync
  Cmd->>Backfill: prepareForRowPush
  Cmd->>API: finalize when lines not in-flight
```

### `prepareForRowPush` pipeline (order)

1. `requeueFailedDocumentLineRows`
2. `remediatePendingDuplicateUnitCreates` + `remediateDuplicateRowJobsByEntity`
3. `cancelStaleDocumentRowJobs`
4. `cancelInvalidLineRowJobs`
5. `cancelUnsupportedLineRowJobs`
6. `cancelUnsupportedFinalizeCommands`
7. `cancelRedundantHeaderUpdates`
8. `ensureItemsForPendingLineRows`
9. `ensureHeadersForPendingLineRows`
10. `_enqueueMissingLines` (from pending finalize commands)

---

## 5. File inventory — all unstaged paths (~46)

**Commit these (sync work): 16 paths**

| Path | Role |
|------|------|
| `apps/client/lib/features/command_sync/application/document_row_backfill.dart` | **New** — backfill + hygiene |
| `apps/client/test/features/command_sync/document_row_backfill_test.dart` | **New** — tests |
| `apps/client/lib/core/sync/engine/sync_coordinator.dart` | Multi-pass push, remediation |
| `apps/client/lib/core/sync/queue/sync_queue.dart` | Queue helpers, dedupe, requeue |
| `apps/client/lib/core/sync/providers/sync_providers.dart` | Wire backfill + item local |
| `apps/client/lib/features/command_sync/application/command_sync_runner.dart` | Defer/cancel/dedupe commands |
| `apps/client/lib/features/command_sync/application/command_sync_providers.dart` | DI for backfill |
| `apps/client/lib/features/command_sync/application/command_aware_sync_engine.dart` | Hook ordering (minor) |
| `apps/client/lib/features/sales/data/sales_local_data_source.dart` | Header/line sync version |
| `apps/client/lib/features/purchases/data/purchase_local_data_source.dart` | Same |
| `apps/client/lib/features/sales/data/sales_document_sync.dart` | `resetHeaderSyncAck`, ack meta |
| `apps/client/lib/features/purchases/data/purchase_document_sync.dart` | Same |
| `apps/client/lib/features/auth/application/auth_provider.dart` | Pass `AuthState` to collaborator open |
| `apps/client/lib/features/collaboration/application/collaborator_company_open.dart` | No `read(authProvider)` in login |
| `apps/client/lib/features/business/application/business_service.dart` | Deferred `invalidate(businessListProvider)` |
| `apps/client/test/core/sync/sync_queue_service_test.dart` | Dedupe / unit tests |

**Docs**

| Path | Role |
|------|------|
| `docs/12-sync-command-row-fix-handoff.md` | This file |

**Likely accidental — revert before commit (~28 paths)**

Generated / unrelated codegen noise from local `build_runner` or line endings (not part of sync design):

- `apps/client/lib/core/database/database.g.dart`
- `apps/client/lib/features/auth/application/auth_provider.g.dart`
- `apps/client/lib/features/auth/models/auth_session.freezed.dart`
- `apps/client/lib/features/auth/models/auth_session.g.dart`
- `apps/client/lib/features/business/application/business_profile_controller.g.dart`
- `apps/client/lib/features/business/application/create_business_controller.g.dart`
- `apps/client/lib/features/dashboard/application/dashboard_provider.g.dart`
- `apps/client/lib/features/dashboard/application/global_search_provider.g.dart`
- `apps/client/lib/features/inventory/application/inventory_items_provider.g.dart`
- `apps/client/lib/features/inventory/models/dto/item_dto.g.dart`
- `apps/client/lib/features/inventory/models/dto/item_summary_dto.freezed.dart`
- `apps/client/lib/features/inventory/models/dto/item_summary_dto.g.dart`
- `apps/client/lib/features/parties/application/party_service.g.dart`
- `apps/client/lib/features/pos/application/pos_cart_provider.g.dart`
- `apps/client/lib/features/pos/application/pos_sale_service.g.dart`
- `apps/client/lib/features/purchases/application/add_purchase_form_provider.g.dart`
- `apps/client/lib/features/purchases/application/add_purchase_order_form_provider.g.dart`
- `apps/client/lib/features/sale_screen/application/return_source_invoices_provider.g.dart`
- `apps/client/lib/features/sale_screen/application/sale_screen_ui_state_provider.g.dart`
- `apps/client/lib/features/sales/application/add_sale_form_provider.g.dart`
- `apps/client/lib/features/credit_note_form_provider.g.dart` *(if present in diff)*
- `apps/client/lib/features/sales/application/delivery_challan_form_provider.g.dart`
- `apps/client/lib/features/sales/application/payment_in_provider.g.dart` *(if only .g.dart)*
- `apps/client/lib/features/sales/application/sale_document_form_provider.g.dart`
- `apps/client/lib/features/sales/application/sale_order_form_provider.g.dart`
- `apps/client/lib/features/sales/application/sales_service.g.dart`
- `apps/client/lib/features/subscription/application/create_order_provider.g.dart`
- `apps/client/lib/features/subscription/application/plans_pricing_view_provider.g.dart`

**Unrelated feature diff — review separately**

| Path | Note |
|------|------|
| `apps/client/lib/features/integrations/nazdikwala/presentation/desktop/nazdikwala_integration_screen.dart` | Not sync; exclude from sync PR unless intentional |

**Approximate diff size (sync sources only):** ~765 insertions, ~66 deletions across 13 files (`git diff --stat` on sync paths).

---

## 6. API behavior reference (unchanged in this work)

| File | Relevant behavior |
|------|-------------------|
| `apps/api/src/modules/sync/apply/row-applier.ts` | `guardSalesLineParentDraft` → `NOT_FOUND` if parent missing; insert errors → `VALIDATION_FAILED` with raw DB message |
| `apps/api/src/modules/sync/apply/row-entities.ts` | Allowed sales/purchase document types |
| `apps/api/src/modules/sync/apply/commands/finalize-*.handler.ts` | **Without lines** → `VALIDATION_ERROR` |

Client must align with this; we did **not** change API schema for this investigation.

---

## 7. Why it may still fail on the device (hypotheses)

Ordered by likelihood given Session B logs:

1. **Items never pushed for this business** — Lines reference `item_id`s that exist only in local SQLite (`sync_version == 0` but `ensureItemsForPendingLineRows` not run early enough, or item payload rejected).
2. **Lines already on server (duplicate PK)** — Earlier partial success + local `sync_version == 0` → insert fails; remediation needs pull or manual ack (implemented: cancel + `updateAckMeta`; needs verification).
3. **Header ack locally set, header missing or non-draft on server** — Skip re-enqueue header; lines fail with DB error not `NOT_FOUND`; may need **forced header re-create** or server cleanup.
4. **Poisoned sync queue** — Jobs accumulated over months; **reset queue rows** for this business after backup may be faster than incremental hygiene.
5. **Purchase `03681d6b…` wrong `document_type`** — If local doc is `purchase_order`, not `purchase_bill`, row sync guard rejects header; finalize never succeeds.
6. **Estimate finalize `e18d3561…`** — Should be cancelled by `cancelUnsupportedFinalizeCommands`; if still pending, old binary or queue not cleared.
7. **Concurrent sync triggers** — `applicationResume` + `periodicTimer` overlapping long pushes (~19s); race on `markRunning` / pass boundaries (lower probability).

### Suggested forensic steps (next engineer)

1. On device, query Drift `sync_queue` for `business_id = 135d0010-…`: group by `entity_type`, `status`.
2. For failing line mutation, check local `items_local.sync_version` for each `item_id` in payload.
3. For each parent doc ID, check `sales_documents_local.sync_version` and `document_type`.
4. Copy **one full** API error `message` for a line insert (not truncated) — distinguishes FK vs unique vs check constraint.
5. Optional nuclear option: export business backup, clear `sync_queue` failed/pending document rows, re-run `prepareForRowPush` + full sync (product decision).

---

## 8. Verification checklist

```bash
cd apps/client
flutter test test/features/command_sync/document_row_backfill_test.dart
flutter test test/core/sync/sync_queue_service_test.dart
dart analyze lib/core/sync lib/features/command_sync
```

Manual:

1. **Full stop** + `flutter run -d windows` (not hot reload).
2. Watch logs for push batches: expect **items** and **sales_documents** / **purchase_documents** before **`*_document_lines`**.
3. Target: `Sync complete (push>0, failures=0)`; commands not permanently failed.

If still red, capture first `sync/push` `errors[]` and pending queue counts from UI.

---

## 9. Recommended commit strategy

1. `git checkout -- apps/client/lib/**/*.g.dart apps/client/lib/**/*.freezed.dart` (and other generated noise listed in §5).
2. Stage only §5 “Commit these” + this doc.
3. Message example: *Fix document row sync ordering and queue hygiene before finalize commands.*
4. Do **not** include nazdikwala screen unless that change is intentional.

---

## 10. Longer-term fixes (not done)

| Item | Rationale |
|------|-----------|
| Enqueue header+lines at **write time** in `sales_invoice_command_repository` / purchase repos | Reduces dependence on backfill for historical data |
| Split `DocumentRowBackfill` | ~600+ lines; separate hygiene vs enqueue |
| Reuse `ItemMasterRepository` payload builder in backfill | Avoid drift from item sync payload |
| ADR in `09-decisions.md` | “Backfill before row push” as permanent pattern |
| Server tool or admin endpoint to inspect draft docs per business | Faster than client-only forensics |
| Queue migration script for stuck businesses | One-shot cleanup |

---

## 11. Master prompt (continue in a new session)

```text
Billing Baba — sync still failing on Windows; read docs/12-sync-command-row-fix-handoff.md.

Goals:
1. Confirm with full push error messages (not truncated) whether line failures are item FK, duplicate PK, or other.
2. Inspect local sync_queue + sales_documents_local + items_local for business 135d0010-7dad-4d99-be35-ee88fe2f2edf.
3. Fix remaining gap (likely: force header re-enqueue when line insert fails despite headerSync>0, or queue reset).
4. Commit only §5 sync files; revert *.g.dart noise.
5. Optional: ADR + enqueue-at-write-time in command repositories.

Key files: document_row_backfill.dart, sync_coordinator.dart, sync_queue.dart, command_sync_runner.dart.
```

---

*Last updated: 2026-11-10 (post user report: still not fixed on device).*
