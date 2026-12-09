# Import Parties From Another Business Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Desktop Import Parties opens on a method picker (Excel / Another Business); the business path passes the lock check, lets the user tick parties, optionally brings balances, and imports.

**Architecture:** Reuse the Excel flow's validation by converting source `PartyModel`s into `ParsedImportPartyExcelRow`s and calling `ImportPartiesExcelService.buildPreviewRows`; commit through the existing `commitImportPartyRows`. Source data is read inside `runProtectedCompanyAction` (temporary session switch, passcode gate) and returned as plain data before the session is restored.

**Tech Stack:** Flutter, Riverpod, go_router, flutter_test.

**Spec:** `docs/superpowers/specs/2026-12-02-import-parties-from-business-design.md`

## Global Constraints

- Desktop only; mobile (`presentation/mobile/import_parties_page.dart`) is unchanged.
- Balances checkbox default is OFF; when off every opening balance is `'0.00'`.
- Balance when ON = source outstanding from `projectedPartyBalance(party, outstandingIndex)` (positive = to receive, negative = to pay), formatted with 2 decimals, written as `openingBalance` string.
- Never read a locked business's data unless `runProtectedCompanyAction` returned non-null (denied returns null).
- Current business is excluded from the picker. Copy transactions, groups' membership links, images: NO. `partyGroup` is copied as a plain text name (same as Excel).
- Do not duplicate `_MethodCard`; lift it out of `import_items_content.dart`.
- Do not commit unless the user asks.

## Review Focus

- Source business has zero parties: empty state, no crash.
- Source party has no/invalid mobile: shows as an error row, not importable, import of others still works.
- Source party duplicates an existing party (name, phone or GSTIN) in the current business: shown as duplicate, unticked.
- Passcode cancelled/wrong: nothing loaded, picker stays usable.
- Offline / switch failure: toast with message, original session restored (handled by `runProtectedCompanyAction`).

---

### Task 1: Source-party mapping (pure logic)

**Files:**
- Create: `apps/client/lib/features/utilities/application/import_parties_from_business_mapper.dart`
- Test: `apps/client/test/features/utilities/import_parties_from_business_mapper_test.dart`

**Interfaces:**
- Produces:
  - `class SourcePartiesSnapshot { const SourcePartiesSnapshot({required this.parties, required this.outstandingIndex}); final List<PartyModel> parties; final Map<String, double> outstandingIndex; }`
  - `List<ImportPartyPreviewRow> buildBusinessImportPreviewRows({required SourcePartiesSnapshot source, required List<PartyModel> existingParties, required bool includeBalances})`
- Consumes: `ImportPartiesExcelService.buildPreviewRows`, `ParsedImportPartyExcelRow` (fields: sheetRowNumber, partyName, mobile, partyType, email, gstin, state, partyGroup, openingBalance — check constructor order in `import_parties_excel_parser.dart`), `projectedPartyBalance`.

- [ ] **Step 1: Write failing tests** in the test file, using small `PartyModel(id:, name:, phone:, ...)` fixtures:
  - `balances off -> every importResult.openingBalance == '0.00'`
  - `balances on, source outstanding 1500 -> importResult.openingBalance == '1500.00'`
  - `balances on, source outstanding -250 -> '-250.00'` (payable stays negative)
  - `party with same name as existing -> status duplicate, not selectable (canImport false)`
  - `party with empty phone -> status error`
  - `empty source -> empty list`
- [ ] **Step 2:** Run `flutter test test/features/utilities/import_parties_from_business_mapper_test.dart` in `apps/client`. Expected: FAIL (file/symbols missing).
- [ ] **Step 3:** Implement the two symbols. Convert each `PartyModel` to `ParsedImportPartyExcelRow` (sheetRowNumber = index+1; mobile = `party.phone`; partyType = `party.partyType`; openingBalance string = balances on ? `projectedPartyBalance(party, source.outstandingIndex).toStringAsFixed(2)` : `'0.00'`), then delegate to `ImportPartiesExcelService.buildPreviewRows`.
- [ ] **Step 4:** Re-run the test. Expected: PASS. Also run the existing `import_parties_excel_service_test.dart`; expected PASS.

### Task 2: Protected reader for another business

**Files:**
- Create: `apps/client/lib/features/utilities/application/import_parties_business_reader.dart`

**Interfaces:**
- Produces: `Future<SourcePartiesSnapshot?> readPartiesFromBusiness(BuildContext context, WidgetRef ref, {required CompanyListEntry entry, required bool includeBalances})` — returns null when the passcode is denied or the action did not run; throws on read failure (caller shows toast).
- Consumes: `runProtectedCompanyAction` (company_passcode_gate.dart), `partyServiceProvider`, `fetchSyncedPartyOutstandingIndex(Ref)`.

- [ ] **Step 1:** Implement. Inside `action:` (session is now the source business), `await ref.read(partyServiceProvider.future)` then `fetchParties()`; if `includeBalances`, compute the outstanding index through the same call `parties_providers.dart:46` uses (`partyOutstandingIndexProvider`, reading it after the switch). Return the plain `SourcePartiesSnapshot` before the action ends.
- [ ] **Step 2: Verify the scope risk.** The providers must resolve to the SOURCE business after the switch. Check `partyServiceProvider` / `partyOutstandingIndexProvider` watch the auth/business scope and that they are not cached from the current business (compare how `edit_business_dialog.dart` / `company_session_service.dart` trigger `invalidateAllBusinessScopedProvidersOn`). If stale, call `invalidateAllBusinessScopedProvidersOn(container)` after the switch inside the action, and re-read. Run `flutter analyze` on the file: no issues.

### Task 3: Shared method-card widget + picker page

**Files:**
- Modify: `apps/client/lib/features/utilities/presentation/desktop/widgets/import_items_content.dart` (lift `_MethodCard`, `_SelectionRadio` into a new public file, import it)
- Create: `apps/client/lib/features/utilities/presentation/desktop/widgets/import_method_card.dart` (`ImportMethodCard` with the same params as `_MethodCard`)
- Create: `apps/client/lib/features/utilities/presentation/desktop/widgets/import_parties_content.dart`
- Modify: `apps/client/lib/features/utilities/presentation/desktop/import_parties_page.dart` (return `const ImportPartiesContent()`)

**Interfaces:**
- Produces: `enum ImportPartiesMethod { excel, business }`; `ImportPartiesContent` (ConsumerStatefulWidget) with title `Import Parties`, subtitle `Select Import Method`, two cards in the same layout/styling as Import Items (Excel card icon `table_chart_outlined`, text "Import party data from excel files in your system"; Business card icon `storefront_outlined`, title `Import From Another Business`, text "Copy parties from one of your other businesses. Locked businesses ask for their passcode first."), Continue button. Excel selected by default.
- Consumes: `ImportPartiesExcelContent(onBack:)`, `importPartiesExcelProvider.notifier.reset()`, Task 4's `ImportPartiesFromBusinessContent(onBack:)`.

- [ ] **Step 1:** Extract the card widgets (pure move, no visual change); confirm Import Items still compiles (`flutter analyze`).
- [ ] **Step 2:** Build `ImportPartiesContent` mirroring `ImportItemsContent` (state flags `_showExcelFlow`, `_showBusinessFlow`; Continue resets the Excel provider before showing the Excel flow).
- [ ] **Step 3:** `flutter analyze` on touched files: no issues.

### Task 4: Business picker, party selection dialog, import

**Files:**
- Create: `apps/client/lib/features/utilities/presentation/desktop/widgets/import_parties_from_business_content.dart`
- Create: `apps/client/lib/features/utilities/presentation/desktop/widgets/import_parties_select_dialog.dart`
- Create: `apps/client/lib/features/utilities/presentation/desktop/widgets/import_parties_result_dialog.dart` (extract the summary `AlertDialog` from `import_parties_excel_content.dart:304-353` into `Future<void> showImportPartiesResultDialog(BuildContext, ImportPartiesResult)`; make the Excel screen call it)

**Interfaces:**
- Produces: `ImportPartiesFromBusinessContent({required VoidCallback onBack})`; `Future<List<ImportPartyPreviewRow>?> showImportPartiesSelectDialog(BuildContext context, {required String businessName, required SourcePartiesSnapshot source, required List<PartyModel> existingParties})` returning the rows to import (rows with `isSelected: true`), null if cancelled. Dialog holds its own `includeBalances` bool (default false) and rebuilds rows via `buildBusinessImportPreviewRows` whenever it toggles; features: search box (name/mobile), per-row checkbox (valid rows only), Select All (valid rows), badge with `issueMessage` for duplicate/error rows, checkbox label `Import balances (to receive / to pay)`.
- Consumes: `companyDirectoryProvider` (list of `CompanyListEntry`, skip `entry.id == current` / `isCurrent`, also skip entries with `scheduledDeletionAt != null`), `readPartiesFromBusiness`, `commitImportPartyRows(ref.read(partyListProvider.notifier), rows)`, `showImportPartiesResultDialog`, `DesktopAppToast` for errors.

- [ ] **Step 1:** Business list screen: back button + title `Import Parties From Another Business`, a card list of businesses (name, relationship, lock icon when the device has app lock for it — determine via `appLockRepositoryFactoryProvider(entry.id)` -> `loadSettings(...)`.appLock, loaded lazily per row; unknown = no icon). Empty state: "You have no other business to import from."
- [ ] **Step 2:** On tap: show a loading overlay, call `readPartiesFromBusiness` with `includeBalances: true` (load balances once; the dialog decides whether to apply them). Null -> do nothing. Exception -> toast with `OfflineUiMessages.messageFor` / `ApiErrorParser` as in `company_list_cloud_backup.dart`.
- [ ] **Step 3:** Empty source -> toast "That business has no parties." Otherwise open the select dialog with `existingParties: ref.read(partiesListProvider)` (await `partyListProvider.future` first, as `ImportPartiesExcelNotifier.parseBytes` does).
- [ ] **Step 4:** On confirm, run `commitImportPartyRows`, show `showImportPartiesResultDialog`, then `onBack`. Wrap in the same `ApiValidationException` / `PartyException` / `Object` catches as `_confirmImport` in the Excel screen.
- [ ] **Step 5:** `flutter analyze` (whole `apps/client`): no new issues.

### Task 5: Verify

- [ ] **Step 1:** `flutter test test/features/utilities` in `apps/client`: all pass.
- [ ] **Step 2:** Run the app on desktop (use the `run` skill). Manually check: picker shows two cards; Excel card still reaches the old screen; business with no lock opens directly; locked business asks passcode and wrong code loads nothing; balances unticked -> imported parties show 0 balance, ticked -> to-receive/to-pay match the source; current business session is unchanged afterwards. State in the final report which of these were actually exercised.
