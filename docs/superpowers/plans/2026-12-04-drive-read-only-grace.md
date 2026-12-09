# Drive read-only window Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** When the owner's plan is inactive, Drive stays view-only for 45 days after `plan_expires_at`, then locks.

**Architecture:** `DriveAccessService` reads the owner's entitlements (`licensed`, `expiresAt`) and decides per request mode (`'read' | 'write'`). Routes pass the mode. The app reads `read_only` / `read_only_until` from `GET /drive/me` and hides write actions.

**Tech Stack:** Bun + Fastify + Drizzle (API, `bun test`), Flutter/Riverpod (client).

**Spec:** `docs/superpowers/specs/2026-12-04-drive-read-only-grace-design.md`

## Global Constraints
- `DRIVE_READ_ONLY_GRACE_DAYS = 45`.
- No expiry date → no window.
- WhatsApp assistant unchanged (already blocks unlicensed owners).

## Review Focus
- Write during window → 403 `DRIVE_READ_ONLY` with the end date in the message (not a generic licence error).
- Exactly at/after `expiresAt + 45d` → `LICENSE_REQUIRED` for reads.
- Member with grant in window → read ok, write refused; member without grant still `DRIVE_ACCESS_DENIED`.
- Upload link issued before lapse → refused after lapse.
- Renewal → full access immediately (licensed wins regardless of dates).

---

### Task 1: Access service modes
**Files:** Modify `apps/api/src/modules/drive/drive-access.ts`; Test `apps/api/tests/unit/drive/drive-access.test.ts`

**Interfaces (produces):**
- `Entitlements = { resolveOwnerAccountIdForBusiness(b): Promise<string|null>; getAccountEntitlements(a): Promise<{ licensed: boolean; expiresAt: string | null }> }`
- `DriveAccessService(store, entitlements, now = () => new Date())`
- `resolve(who, mode: 'read' | 'write'): Promise<{ scope; isOwner; readOnlyUntil: Date | null }>`
- `status(who): Promise<{ licensed; hasAccess; isOwner; readOnly: boolean; readOnlyUntil: Date | null }>`
- `assertOwnerCanWrite(ownerAccountId): Promise<void>` (upload link)
- `setAccess` requires write access.

- [ ] Tests: licensed read/write ok; 10 days after expiry read ok (`readOnlyUntil` = expiry+45d), write → `DRIVE_READ_ONLY`; 46 days after → read `LICENSE_REQUIRED`; null expiry → `LICENSE_REQUIRED`; status in window `{licensed:false, readOnly:true}`; setAccess in window → `DRIVE_READ_ONLY`.
- [ ] Run, see fail; implement; run, see pass.

### Task 2: Routes
**Files:** Modify `apps/api/src/modules/drive/drive.routes.ts`; Test `apps/api/tests/unit/drive/drive-routes.test.ts`
- [ ] Reads (`/files` GET, `/usage`, `/files/:id/url`) → `'read'`; `PUT /files`, `DELETE /files/:id` → `'write'`.
- [ ] `/me` adds `read_only`, `read_only_until` (ISO or null).
- [ ] `/upload/:token` GET and PUT call `access.assertOwnerCanWrite(claims.accountId)`; refused → existing 410-style "expired" response with plan message.
- [ ] Tests: in-window list 200, upload 403 `DRIVE_READ_ONLY`, delete 403; `/me` shape.

### Task 3: Client
**Files:** `apps/client/lib/features/drive/domain/drive_models.dart`, `apps/client/lib/features/drive/presentation/drive_page.dart`
- [ ] `DriveMe` gets `readOnly`, `readOnlyUntil` (DateTime?).
- [ ] Page: show content when `licensed || readOnly`; in read-only hide Upload, Manage access, Share, Delete; banner "Your plan has ended. Drive is view-only until d MMM yyyy. Renew to upload, share or delete." with Renew button (`showSubscriptionRequiredDialog`).
- [ ] `flutter analyze` on the two files clean.
