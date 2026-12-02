# Import Parties: method picker + import from another business (desktop)

## Intent
A business owner running retail and wholesale wants two separate businesses and needs to copy parties from one into the other without re-entering them or going through Excel.

## Goals
- Import Parties page opens on a method picker (same look as Import Items): **Import From Excel** and **Import From Another Business**.
- Excel card -> existing `ImportPartiesExcelContent` flow, unchanged.
- Another Business card -> pick a business (current one excluded) -> lock check -> pop-up to select parties -> import.
- Pop-up has an "Import balances (to receive / to pay)" checkbox, default off.

## Non-goals / anti-goals
- No transactions, party groups, images or party-to-party links are copied.
- No ongoing sync; imported parties are independent copies.
- Mobile is out of scope.
- Must never read a locked business's data without a verified passcode.

## Approaches considered
1. **Temporary session switch via `runProtectedCompanyAction` (chosen).** Reuses the existing passcode gate; session is restored afterwards. Cost: brief switch, can fail offline (existing restore/lock fallback handles it).
2. Read the source business's local DB directly: needs new DB-opening and lock handling; more work and risk.
3. Fetch from server: only works for backed-up businesses, stale and offline-hostile.

## Design
- `ImportPartiesContent` (new, mirrors `ImportItemsContent`) hosts the picker and switches between Excel flow and business flow. `desktop/import_parties_page.dart` renders it instead of the Excel screen directly. `_MethodCard` is shared or lifted out of `import_items_content.dart` rather than duplicated.
- Business list comes from the existing company directory provider, minus the current business, with a lock icon where the device has an app lock for it.
- On business selection, call `runProtectedCompanyAction` with an action that reads that business's parties and, only if requested, its outstanding balances (`fetchOutstandingIndex`). The action returns plain data (list of party records plus balance map) before the session is restored. Denied passcode returns null and nothing is shown.
- Selection dialog: search, per-row tick, Select All, balance checkbox, Import button.
- Balances: when ticked, new party opening balance = source's current outstanding (source opening balance + ledger effect); positive = to receive, negative = to pay, following the existing opening-balance convention. When unticked, opening balance is `0.00`.
- Import: map to `ImportPartyPreviewRow`s (`AddPartyResult`) and run through `commitImportPartyRows`, so duplicate-name and mobile validation and the result summary match the Excel flow.
- Errors: offline or switch failure shows a toast with the existing messages; empty source business shows an empty state.

## Left to the builder
Exact dialog sizing, and how the sign convention of the opening balance maps to to-receive/to-pay (follow `party_projection_service.dart`).
