# Account deletion

Deleting an account takes two steps, so a stolen phone or an unlocked app cannot wipe a business:

1. **Request, with an OTP.** `POST /api/v1/auth/me/deletion` (also `DELETE /api/v1/auth/me`) needs proof that the
   caller controls the account's mobile number: `{ "access_token": "<MSG91 OTP access token>" }`, verified with MSG91
   and matched against the account's number, or `{ "review_otp": "…" }` for the App Review account only. A signed-in
   session alone is refused (`400 OTP_REQUIRED`); a wrong OTP or another number's OTP gets `403`, and repeated failures
   are throttled (`429`). The app's mock OTP token is accepted only while dev login is enabled (never in production).
2. **Cooling-off period.** The account is scheduled for deletion `ACCOUNT_DELETION_GRACE_DAYS` (7) days later
   (`accounts.scheduled_deletion_at`). Asking again keeps the original date. `GET /api/v1/auth/me/deletion` returns
   the pending date (or `null`).
3. **The account cannot be used while it waits.** Requesting deletion signs it out everywhere: every refresh token and
   remembered device (device trust) is revoked. Until the deletion runs or is cancelled:
   - A session from before the request gets `401 ACCOUNT_DELETION_PENDING` on every request and on token refresh; the
     app signs out and tells the user why.
   - Signing in again (OTP) works, but the session response carries `account_deletion: { scheduled_deletion_at,
     grace_days }` and the session may only use `GET /auth/me/deletion`, `POST /auth/me/cancel-deletion` and
     `POST /auth/logout`; everything else gets `403 ACCOUNT_DELETION_PENDING`. The app keeps that session in memory and
     asks: **Cancel deletion & sign in** (cancels, then signs in normally) or **Keep deletion** (signs out).
   - Such a new session can cancel without another OTP, because its sign-in was itself OTP-verified after the request.
     Otherwise cancelling needs an OTP (`{ "access_token": … }` or `{ "review_otp": … }`).

   Sessions are told apart by the access token's `issued_at_ms` claim compared with `accounts.deletion_requested_at`
   (tokens without the claim count as older). The check sits in the `authenticate` preHandler, using the same 30 s
   per-account cache as the account-exists check; the request and cancel update that cache at once.

Company passcodes (app lock / edit-delete PIN) are not asked for: they are per company and per device, never reach
the server, and can themselves be reset with an OTP, so the OTP is the real proof of ownership.

`account-deletion.scheduler.ts` runs shortly after startup and then hourly, and erases every account whose date has
passed in **one database transaction** per account (`src/modules/auth/account-purge.ts`). If anything fails the
transaction rolls back, the account is untouched, and it is retried on the next run (`account deletion: failed to
erase account`).

## Other signed-in devices
When the account is erased, the hashes of its live refresh tokens (and of those its deletion request revoked) are kept in `deleted_account_sessions` (no link to a
person; removed once the token would have expired). Every authenticated request checks the account still exists
(cached 30 s per account). Any device still signed in therefore gets `401 ACCOUNT_DELETED` on its next request or
token refresh; the app then signs out, wipes its local database and tells the user the account was deleted. A device
that was offline does this when it next connects.

## Deleted
- The account, all of its user/membership rows, refresh tokens and device-trust tokens.
- Every business the account **owns**, and everything inside it: parties/customers, items, invoices and
  lines, payments, expenses, purchases, stock, ledgers, CRM data, sync metadata, invitations, share tokens,
  notification logs, integrations, media registry rows (found by walking the live foreign-key graph, so new
  tables are covered automatically).
- Uploaded files (avatar, item/party images, attachments) are removed from object storage after commit
  (best-effort; failures are logged as `account deletion: failed to delete stored object`).
- The account's membership in businesses owned by other people. Those businesses are left untouched; fields
  that merely point at the deleted user (e.g. `created_by`) are set to NULL.

## Retained (legal / tax record keeping)
`subscriptions`, `subscription_payments`, `subscription_history` rows are kept for GST/tax bookkeeping, with
`account_id` and `business_id` set to NULL. They no longer link to a person or business.

## Apple subscriptions
Deleting an account does **not** cancel an Apple subscription (only Apple can). The in-app delete dialog tells iOS users to cancel in
Settings > Subscriptions. The retained `subscriptions` row (Apple `originalTransactionId`, product, dates, no account link) lets later
App Store Server Notifications be recorded without an owner (`outcome: unbound`) and prevents the same Apple subscription from
re-granting access to a different account without a restore on that account.

## Not covered
- Third-party processors (MSG91 delivery logs, Razorpay records) follow their own retention policies.
- Database backups age out on the hosting provider's backup schedule.

## Company deletion
`DELETE /api/v1/businesses/:id` (owner only) schedules the company for deletion 30 days later. Until it is erased,
the owner can cancel with `POST /api/v1/businesses/:id/cancel-deletion`; nothing else cancels it.

The API process checks shortly after startup and then hourly (`business-deletion.scheduler.ts`). Each due company
is erased in its own transaction with the same rules as account deletion: all company data and uploaded files are
removed, tax records are retained and detached, and the owner's and members' accounts are kept. A failed company is
logged (`company deletion: failed to erase company`) and retried on the next run.

Companies soft-deleted (`is_deleted = true`) by earlier releases are not processed.

## Tests
`tests/integration/account-deletion.integration.test.ts` and `business-deletion.integration.test.ts`
(need `DATABASE_URL`, `JWT_SECRET`).
