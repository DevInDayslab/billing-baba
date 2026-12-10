-- Account deletion is requested with an OTP and carried out after a cooling-off period, so it can be
-- cancelled (e.g. when a phone was stolen). The hourly deletion job erases accounts whose time has come.
ALTER TABLE "accounts" ADD COLUMN IF NOT EXISTS "deletion_requested_at" timestamp with time zone;--> statement-breakpoint
ALTER TABLE "accounts" ADD COLUMN IF NOT EXISTS "scheduled_deletion_at" timestamp with time zone;--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_accounts_scheduled_deletion" ON "accounts" ("scheduled_deletion_at") WHERE "scheduled_deletion_at" IS NOT NULL;
