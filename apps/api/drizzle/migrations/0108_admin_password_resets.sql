-- One-time links for admins who forgot their password. Only a SHA-256 of the token is stored.
CREATE TABLE IF NOT EXISTS "admin_password_resets" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"admin_user_id" uuid NOT NULL REFERENCES "admin_users"("id") ON DELETE CASCADE,
	"token_hash" text NOT NULL,
	"expires_at" timestamp with time zone NOT NULL,
	"used_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_admin_password_resets_token" ON "admin_password_resets" ("token_hash");--> statement-breakpoint
CREATE INDEX IF NOT EXISTS "idx_admin_password_resets_user" ON "admin_password_resets" ("admin_user_id","created_at");
