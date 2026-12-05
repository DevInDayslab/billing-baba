# Account deletion

`DELETE /api/v1/auth/me` permanently deletes the signed-in account in **one database transaction**
(`src/modules/auth/account-purge.ts`). If anything fails the transaction rolls back and the account is untouched.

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
