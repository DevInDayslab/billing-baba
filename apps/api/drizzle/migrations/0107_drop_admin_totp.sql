-- Two-factor sign-in for the admin panel has been removed.
ALTER TABLE "admin_users" DROP COLUMN IF EXISTS "totp_secret_enc";
--> statement-breakpoint
ALTER TABLE "admin_users" DROP COLUMN IF EXISTS "totp_enabled_at";
--> statement-breakpoint
ALTER TABLE "admin_users" DROP COLUMN IF EXISTS "totp_last_step";
