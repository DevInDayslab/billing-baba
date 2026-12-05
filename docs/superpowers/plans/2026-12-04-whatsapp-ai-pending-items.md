# WhatsApp & AI pending items — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the five open items of Phase 2 §3.2/§3.3: coupon and referral codes in WhatsApp sign-up, a Drive screen in the app (with per-member access), the PDF template choice in the app (including the app's own printing), and line details (serial, batch, model, mfg/exp date, size) from WhatsApp.

**Architecture:** Every item reuses an existing service: `CouponService.preview` / `SubscriptionService.createPaymentLink(couponCode)` / `ReferralService.apply` for codes; `DriveService` + `AccountEntitlementService` for Drive; the synced `business_settings.client_preferences.invoice_template` blob for templates (already written by WhatsApp, already read by the server PDF generator); the existing `sales-document` line fields for line details. New code is limited to glue, one table (`drive_access_grants`), one Flutter feature folder (`features/drive`) and one Flutter PDF template (Modern).

**Tech Stack:** API: Bun, Fastify, Drizzle/Postgres, zod, `bun test`. App: Flutter, Riverpod, Dio, `pdf` package, `flutter test`.

**Spec:** [docs/phase-2-scope.md](../../phase-2-scope.md) §3.2 and §3.3 Status blocks, plus the decisions recorded below.

## Decisions (from the product owner, 2026-12-04)

1. Codes in WhatsApp sign-up: one optional step after the plan is chosen; a code is tried as a coupon first, then as a referral code; the discount is shown before the payment link; a second code can be added the same way.
2. Template: the app's own printing also follows the choice (Standard, GST commercial, Modern + accent colour).
3. Drive in the app: full screen with upload. Visible to everyone; users of an unlicensed business see a locked state with an upgrade pop-up that opens Plans & Pricing. The server enforces the licence too.
4. Drive access: the owner always has access and can grant or revoke it per member. Members with access use the same Drive (owner's files, owner's 2 GB) with full use: view, upload, open/share, delete.

## Global Constraints

- Migrations: hand-written SQL, next file `apps/api/drizzle/migrations/0106_drive_access_grants.sql`, plus a `_journal.json` entry (`idx: 106`, `tag: "0106_drive_access_grants"`, `when: 1791950000000`).
- Template ids exactly `standard | commercial | modern`; stored as `client_preferences.invoice_template = { id, accent? }` (accent `#rrggbb`). Accent names and hex values copied from `COLORS` in `apps/api/src/modules/ai-assistant/tools/template-tools.ts`.
- Drive quota stays 2 GB per owner account; WhatsApp limits unchanged.
- Thermal printer setting in the app still prints thermal receipts; the template choice applies to A4 output (same rule as server: "always A4" for templates).
- Line details exist only on sales lines (invoice, quotation, challan). Purchase lines have no such columns: purchase tools must not accept them.
- User-facing copy: short plain English, matching the existing WhatsApp tone.
- API checks: `bun test tests/unit`, `bun run typecheck`, `bun run lint`. App checks: `flutter analyze`, `flutter test`.
- No commits unless the user asks; work on branch `feat/whatsapp-ai-pending-items` from `develop`.

## Review Focus

- A coupon valid for one plan but not the plan chosen → the chat shows the coupon's own reason and stays on the code step (test in Task 1).
- The person changes plan after applying a coupon → the coupon is dropped and the person is told, never charged with a stale discount (test in Task 1).
- A member whose access was revoked keeps an open Drive screen → every API call returns 403 `DRIVE_ACCESS_DENIED` and the screen shows the "ask the owner" state (test in Task 2).
- Upload that would exceed the owner's quota from a member's device → 413 with the existing "Drive is full" message (test in Task 2).
- An edit (`propose_edit_document`) of a document whose lines had a batch/expiry → the corrected document keeps them when the model passes them back from `get_document` (test in Task 4).

---

### Task 1: Coupon and referral codes in WhatsApp sign-up

**Files:**
- Modify: `apps/api/src/modules/whatsapp/onboarding/types.ts` (state `code`; data `couponCode`, `couponSummary`, `referralApplied`; port `codes`; `payments.createLink` gains `couponCode?`)
- Modify: `apps/api/src/modules/whatsapp/onboarding/service.ts` (`choosePlan` → code step; new `handleCode`; `sendLink` passes the coupon; "change plan" clears the coupon)
- Modify: `apps/api/src/modules/whatsapp/onboarding/adapters.ts` (implement `codes` with `CouponService` and `ReferralService`; pass `couponCode` to `createPaymentLink`)
- Test: `apps/api/tests/unit/whatsapp/onboarding.test.ts`

**Interfaces:**
- Produces:
  ```ts
  codes: {
    previewCoupon(i: { code: string; accountId: string; planId: string }):
      Promise<{ valid: true; code: string; percent: number; original: string; discount: string; payable: string }
            | { valid: false; reason: string; message: string }>;
    applyReferral(accountId: string, code: string):
      Promise<{ ok: true } | { ok: false; message: string }>;
  }
  ```
  `reason: 'NOT_FOUND'` means "not a coupon": only then is the code tried as a referral code.

- [ ] **Step 1: Write failing tests** in `onboarding.test.ts` (extend `Fake` with a `codes` port and record `couponCode` in `links`):
  - `plan choice asks for a code`: after choosing plan 1, the reply contains `coupon` and `SKIP`, the session state is `code`, and no link was created.
  - `SKIP sends the link without a coupon`: `links[0].couponCode` is `undefined`, the reply contains the URL.
  - `valid coupon shows the discount then the link on SKIP`: code `SAVE20` → reply contains `20% off`, `₹2,999` and `₹2,399`; then `SKIP` → `links[0].couponCode === 'SAVE20'`.
  - `coupon not valid for this plan keeps the step`: preview returns `{valid:false, reason:'PLAN_NOT_ELIGIBLE', message:'This coupon is not valid for the selected plan.'}` → reply contains that message, state stays `code`, `applyReferral` not called.
  - `unknown coupon falls back to referral`: preview `NOT_FOUND`, `applyReferral` ok → reply contains `Referral code saved`, `referralApplied` true.
  - `neither coupon nor referral`: referral returns `{ok:false, message:'This referral code is not valid.'}` → reply contains that message and `SKIP`.
  - `second coupon is refused`: after one coupon is applied, another valid coupon → reply contains `Only one coupon`.
  - `change plan drops the coupon`: in `payment`, reply `3` → plan menu, `couponCode` cleared, reply mentions the coupon was removed.
  - `payment link failure with coupon keeps the step`: `failLink` → reply contains `could not create the payment link`, state `code`.
- [ ] **Step 2: Run** `cd apps/api && bun test tests/unit/whatsapp/onboarding.test.ts` → the new tests FAIL.
- [ ] **Step 3: Implement.** `choosePlan` saves `planId` and moves to `code` with: `"${planLabel}\n\nDo you have a coupon code or a friend's referral code? Type it here, or reply SKIP to get the payment link."`. `handleCode(phone, d, text)`: `isSkip` → `sendLink(plan, d.couponCode)`; else normalise the code (trim, upper-case, max 40 chars) and follow the rules above. After any applied code reply with what was applied plus `"Any other code? Type it, or reply SKIP to get the payment link."`. Coupon summary line: `Coupon ${code}: ${percent}% off. ${formatRupees(original)} → ${formatRupees(payable)}`. On the payment step, include the coupon summary above the link. The button payload `skip` already maps to `skip`.
- [ ] **Step 4: Adapters.** `previewCoupon` loads the plan price via `SubscriptionRepository.getPlanById` and calls `new CouponService(db).preview(...)`; `applyReferral` wraps `new ReferralService(db).apply` and returns the `AppError` message on failure.
- [ ] **Step 5: Run** the onboarding tests, then `bun test tests/unit` and `bun run typecheck` → PASS.

### Task 2: Drive API for the app — access grants, licence, upload

**Files:**
- Create: `apps/api/drizzle/migrations/0106_drive_access_grants.sql` (+ journal entry)
- Modify: `apps/api/src/db/schema/whatsapp/tables.ts` or the Drive schema file that holds `driveFiles` (add `driveAccessGrants`: `id`, `business_id` FK, `account_id` FK, `granted_by` FK accounts, `created_at`; unique `(business_id, account_id)`)
- Create: `apps/api/src/modules/drive/drive-access.ts` (`DriveAccessService`)
- Modify: `apps/api/src/modules/drive/drive.routes.ts` (resolve scope through `DriveAccessService`; licence for every route; new `GET /access`, `PUT /access/:accountId`, `GET /me`, authenticated upload `PUT /files?name=&type=`)
- Modify: `apps/api/src/modules/drive/drive.repository.ts` / `drive.service.ts` only if `saveStream` needs a separate `uploadedBy`
- Test: `apps/api/tests/unit/drive/drive-access.test.ts`, `apps/api/tests/unit/drive/drive-routes.test.ts`

**Interfaces:**
- Produces:
  ```ts
  class DriveAccessService {
    constructor(store: DriveAccessStore, entitlements: Pick<AccountEntitlementService,'resolveOwnerAccountIdForBusiness'|'assertBusinessOperational'>)
    resolve(i: { accountId: string; businessId: string }):
      Promise<{ scope: DriveScope /* owner account + business */; isOwner: boolean }>  // throws DRIVE_ACCESS_DENIED 403, LICENSE errors as today
    listMembers(ownerScope): Promise<{ account_id; name; phone; role; has_access }[]>  // owner only
    setAccess(owner: {accountId; businessId}, memberAccountId: string, enabled: boolean): Promise<void> // owner only; member must be an active company member
  }
  ```
  HTTP (all under the existing Drive prefix, `authenticate` + `requireBusiness`):
  - `GET /me` → `{ licensed: boolean, has_access: boolean, is_owner: boolean }` (never 403, so the app can choose the locked or "ask the owner" state)
  - `GET /files`, `GET /usage`, `GET /files/:id/url`, `DELETE /files/:id`, `PUT /files` → licence + access enforced, scope = owner account
  - `GET /access` → members with `has_access`; `PUT /access/:accountId` body `{ enabled: boolean }` → owner only (403 `FORBIDDEN` otherwise)
- [ ] **Step 1: Write failing unit tests** for `DriveAccessService` with in-memory fakes: owner resolves to own account with `isOwner: true`; member without a grant → `DRIVE_ACCESS_DENIED`; member with a grant → scope uses the owner's account id; revoke then resolve → denied; unlicensed owner → `assertBusinessOperational` error propagates; `setAccess` by a non-owner → `FORBIDDEN`; `setAccess` for an account that is not an active member → `NOT_FOUND`.
- [ ] **Step 2: Write failing route tests** (Fastify `inject` with fakes, same style as `tests/unit/whatsapp/whatsapp-routes.test.ts`): `GET /me` for unlicensed returns `licensed:false` with 200; member upload over quota → 413 with `Your Drive is full`; member with access lists the owner's files.
- [ ] **Step 3: Run** `bun test tests/unit/drive` → FAIL.
- [ ] **Step 4: Implement** migration, schema, `DriveAccessService`, route changes. Upload reuses `service.saveStream(scope, { body, declaredSize, mimeType, originalName })` exactly like the token upload; no WhatsApp notification for app uploads. `bodyLimit` same as the token route.
- [ ] **Step 5: Run** `bun test tests/unit`, `bun run typecheck`, `bun run lint` → PASS.

### Task 3: Drive screen in the app

**Files:**
- Create: `apps/client/lib/features/drive/data/drive_api.dart` (pattern: `features/referral/data/referral_api.dart`)
- Create: `apps/client/lib/features/drive/domain/drive_models.dart` (`DriveFile`, `DriveUsage`, `DriveMe`, `DriveMember`)
- Create: `apps/client/lib/features/drive/application/drive_providers.dart`
- Create: `apps/client/lib/features/drive/presentation/drive_page.dart` (responsive; one page for desktop and mobile like `refer_and_earn_page.dart`)
- Create: `apps/client/lib/features/drive/presentation/drive_access_sheet.dart` (owner's member toggles)
- Modify: `apps/client/lib/core/network/api_endpoints.dart`, `lib/core/routing/app_routes.dart` (`drive = '/drive'`), `lib/core/routing/app_route_table.dart`, `lib/core/shell/desktop_shell.dart`, `lib/features/settings/application/mobile_menu_catalog.dart`
- Test: `apps/client/test/features/drive/drive_models_test.dart`, `apps/client/test/features/drive/drive_page_test.dart`

**Interfaces:**
- Consumes: Task 2 HTTP endpoints and JSON field names (`used_bytes`, `quota_bytes`, `free_bytes`, `file_count`, `percent`, `near_limit`; file `id`, `title`, `category`, `summary`, `mime_type`, `file_size`, `doc_date`, `created_at`).
- Produces: `DriveApi` methods `me()`, `list({String? q, String? category, int offset})`, `usage()`, `downloadUrl(String id)`, `delete(String id)`, `upload({required String path, required String name, required String mimeType, void Function(int sent, int total)? onProgress})`, `members()`, `setAccess(String accountId, bool enabled)`; `DriveException(message)` with user-safe text.
- [ ] **Step 1: Write failing tests:** JSON parsing of each model (sizes as `int`, dates parsed); page states: `licensed:false` shows `Billing Baba Drive is available on paid plans` and an `Upgrade` button; `has_access:false` shows `Ask the business owner for Drive access`; licensed with files lists titles and the usage text `x of 2.00 GB used`.
- [ ] **Step 2: Run** `flutter test test/features/drive` → FAIL.
- [ ] **Step 3: Implement.** Page: usage bar, search field (debounced 400 ms), category chips from the loaded files, list with title / category / size / date, actions Open (download URL → `url_launcher`), Share (download to temp → `share_plus`), Delete (confirm dialog). Upload button uses `file_picker` and shows progress. Locked state: the `Upgrade` button and any upload/delete attempt open the existing subscription-required flow (`presentSubscriptionRequiredForMessage` / `LicenseActionGuard.ensureLicensed`), which leads to Plans & Pricing. Owner sees a `Manage access` action that opens `drive_access_sheet.dart` with a switch per member.
- [ ] **Step 4: Run** `flutter test test/features/drive` and `flutter analyze` → PASS.

### Task 4: Line details from WhatsApp

**Files:**
- Modify: `apps/api/src/modules/ai-assistant/tools/write-tools.ts` (`saleLineSchema` = `lineSchema` + optional `serial_no`, `batch_no`, `model_no`, `mfg_date`, `exp_date`, `size`, each `string max 60`, described "only if the owner stated it"; used by invoice, quotation, challan and edit; purchase keeps `lineSchema`; preview prints the details under the line; `get_document` returns them)
- Modify: `apps/api/src/modules/ai-assistant/actions/types.ts` (`DocLine` gains `details?: LineDetails`; `type LineDetails = { serialNo?; batchNo?; modelNo?; mfgDate?; expDate?; size? }`)
- Modify: `apps/api/src/modules/ai-assistant/actions/commerce.ts` (`addLine` passes `serial_no` … `size`; `getDocumentDetail` reads them)
- Modify: `apps/api/src/modules/ai-assistant/system-prompt.ts` (rule 8c: these can now be added on invoice, quotation and challan lines; never on purchase bills; never invent them)
- Test: `apps/api/tests/unit/ai-assistant/write-and-confirm.test.ts`

**Interfaces:**
- Produces: `formatLineDetails(d: LineDetails): string | null` in `apps/api/src/shared/documents/line-details.ts` → `"Serial: A1 · Batch: B7 · Exp: 2027-03"` (order: Serial, Batch, Model, Mfg, Exp, Size; null when empty). Used by Task 4 previews and Task 5 PDFs.
- [ ] **Step 1: Write failing tests:** invoice with `batch_no:'B7', exp_date:'2027-03'` → preview contains `Batch: B7 · Exp: 2027-03` and the executed `addLine` call receives `batch_no:'B7'`; purchase bill with `batch_no` → `INVALID_ARGUMENTS`; `get_document` returns `batch_no` for a stored line; edit keeps details passed back; `formatLineDetails({})` is `null`.
- [ ] **Step 2: Run** `bun test tests/unit/ai-assistant/write-and-confirm.test.ts` → FAIL.
- [ ] **Step 3: Implement** as listed.
- [ ] **Step 4: Run** `bun test tests/unit`, `bun run typecheck` → PASS.

### Task 5: Line details on server PDFs

**Files:**
- Modify: `apps/api/src/modules/invoice-share/invoice-share.repository.ts` (`listLinesWithItems` selects `serialNo`, `batchNo`, `modelNo`, `mfgDate`, `expDate`, `size`)
- Modify: `apps/api/src/modules/generated-documents/generated-document.pdf-generator.ts` (pass `details: formatLineDetails(line)` into each template's lines)
- Modify: `apps/api/src/modules/invoice-artifacts/invoice-document.pdf-renderer.ts`, `app-template.renderer.ts`, `commercial-template.renderer.ts` (print `details` as a small second line under the item name, escaped)
- Test: `apps/api/tests/unit/invoice-artifacts/line-details-render.test.ts`
- [ ] **Step 1: Write failing test:** each of the three renderers' HTML builders, given a line with `details: 'Batch: B7 · Exp: 2027-03'`, contains that text once under the item name; a line without details renders no empty element.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** `bun test tests/unit`, `bun run typecheck` → PASS.

### Task 6: Template choice in the app (setting + app printing)

**Files:**
- Create: `apps/client/lib/features/settings/models/invoice_template_choice.dart` (`enum InvoiceTemplateId { standard, commercial, modern }`, `class InvoiceTemplateChoice { id; String? accentHex; fromJson; toJson }`, `const kTemplateAccents` = name → hex copied from server `COLORS`)
- Create: `apps/client/lib/features/settings/application/invoice_template_provider.dart` (reads the local `business_settings.client_preferences['invoice_template']`; `save(choice)` calls `BusinessClientPreferencesSync.pushPreference('invoice_template', choice.toJson())`)
- Modify: `apps/client/lib/features/settings/data/business_client_preferences_keys.dart` (add `invoiceTemplate = 'invoice_template'` to `all` so pulls are applied)
- Modify: `apps/client/lib/features/settings/presentation/desktop/print_settings_screen.dart`, `.../mobile/print_settings_screen.dart` (section "Invoice template": three choices with short descriptions, accent colour row shown for Modern, note "Used for A4 prints, PDFs you share and PDFs sent on WhatsApp")
- Create: `apps/client/lib/features/print/templates/a4_modern_document_template.dart` (port of the server Modern layout in `invoice-document.pdf-renderer.ts`, reusing `invoice_pdf_fonts.dart`, `invoice_pdf_widgets.dart`, amount-in-words and UPI QR helpers already used by the app)
- Modify: `apps/client/lib/features/print/application/print_service.dart` (`_renderPdf`: thermal printer → unchanged; otherwise `standard` → `InvoicePrintDocumentService` (today's path), `commercial` → `A4CommercialDocumentTemplate`, `modern` → `A4ModernDocumentTemplate(accent)`)
- Test: `apps/client/test/features/settings/invoice_template_choice_test.dart`, `apps/client/test/features/print/template_selection_test.dart`, `apps/client/test/features/print/a4_modern_document_template_test.dart`

**Interfaces:**
- Produces: `InvoiceTemplateChoice.fromJson(Map<String,dynamic>?)` (unknown or missing → `standard`, invalid hex → no accent); `PrintTemplateSelector.select(PrintableDocument doc, PrintSettings s, InvoiceTemplateChoice c) -> PrintPath` used by `print_service.dart`.
- [ ] **Step 1: Write failing tests:** JSON round trip and fallbacks; selector: thermal → thermal path for every choice, regular + `commercial` → commercial template, regular + `modern` → modern template, delivery challan without pricing → commercial template regardless (today's rule); Modern renders non-empty PDF bytes for an invoice with 35 lines and for a cancelled document.
- [ ] **Step 2: Run** `flutter test test/features/settings test/features/print` → FAIL.
- [ ] **Step 3: Implement.** Saving from the Print screen must keep `print_settings` untouched (merge happens in `pushPreference`).
- [ ] **Step 4: Run** `flutter test`, `flutter analyze` → PASS.

### Task 7: Documentation

**Files:**
- Modify: `docs/phase-2-scope.md` (§3.2/§3.3 Status: move the five items to ✅, note Drive access grants; §3.4 "Capture through WhatsApp onboarding" → ✅)
- Modify: `docs/billing-ai-test-guide.md` (tests for codes in sign-up, line details, Drive app screen and access, template in app; fix the stale "PDF layout and colours cannot be changed from WhatsApp" line)
- Modify: `docs/refer-and-earn.md` (WhatsApp capture)
- [ ] **Step 1:** Update the three docs. **Step 2:** Re-read each changed section against the code.
