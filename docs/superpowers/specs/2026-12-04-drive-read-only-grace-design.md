# Drive read-only window after the plan ends — design

## Intent
When the business owner's plan stops being active, the owner (and members the owner gave Drive access)
should not lose their files instantly. For 45 days they can still browse and open them, but cannot
add, remove or share anything. After 45 days, Drive is fully locked until the owner renews.

## Goals
- Plan inactive, within 45 days of `plan_expires_at`: app Drive is **view-only** (list, search, usage, open/download a file).
- Plan inactive, after 45 days: no Drive access at all (today's behaviour).
- Renewing restores full access immediately.
- App clearly shows view-only mode and the date it ends.

## Non-goals
- No change to the WhatsApp AI assistant: it already refuses every tool for an unlicensed owner (`tool-registry.ts`), which covers "no share / no send" over WhatsApp.
- No deletion of files when the window ends (only access is removed).

## Anti-goals
- Any write path (app upload, WhatsApp upload link, delete) still working while the plan is inactive.

## Approaches
- **A. Derive from `plan_expires_at` (chosen).** `readOnlyUntil = plan_expires_at + 45 days`. No table, no job; self-corrects on renewal.
- B. Record a lapse timestamp via webhook/daily job. More exact with messy billing data, but extra moving parts. Not chosen.

Picked A (owner decision).

## Design
- Constant `DRIVE_READ_ONLY_GRACE_DAYS = 45` in the drive module.
- `DriveAccessService.resolve(who, mode: 'read' | 'write')`:
  - Licensed → full access (existing member-grant rule unchanged).
  - Not licensed, `mode === 'read'`, and `now < plan_expires_at + 45d` → allowed.
  - Otherwise → `LICENSE_REQUIRED` (403). Write attempts during the window get a clear message:
    "Your plan has ended. Drive is view-only until <date>. Renew to upload or delete."
- Expiry date source: the owner account's `plan_expires_at`. If it is null (never subscribed / no date), there is no window.
- Routes: `GET /files`, `GET /usage`, `GET /files/:id/url` → read. `PUT /files`, `DELETE /files/:id` → write.
  `GET/PUT /access` (owner managing member grants) → write (managing sharing counts as sharing).
- WhatsApp upload link `PUT /upload/:token` (and the page `GET /upload/:token`) → require an active plan for the token's owner.
- `GET /me` adds `read_only: boolean` and `read_only_until: ISO date | null`; `licensed` keeps its meaning.
- Client (Flutter Drive page): when `read_only`, hide/disable upload, delete and "manage access", and show a banner:
  "Plan ended. View-only until 18 Jan. Renew to upload." Opening files works as now.

## Calls I made (check these)
- Members with a Drive grant get the same view-only window as the owner.
- Downloading is allowed in the window (opening a file is a signed download link; they are the same thing).
- Managing member access is blocked in the window.
- If `plan_expires_at` is missing, no window. The cancellation date isn't used as a fallback (keep it simple; revisit if cancelled plans lose their expiry date).

## Left to the builder
- Exact banner wording/placement; error code naming for the write-blocked case (can reuse `LICENSE_REQUIRED`).
- Unit tests in `tests/unit/drive/drive-access.test.ts` and `drive-routes.test.ts` covering: licensed, in-window read, in-window write, past-window read, renewal.
