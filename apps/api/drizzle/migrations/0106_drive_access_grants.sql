-- Billing Baba Drive: members (besides the owner) allowed to use the business owner's Drive.
CREATE TABLE IF NOT EXISTS "drive_access_grants" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"business_id" uuid NOT NULL REFERENCES "businesses"("id"),
	"account_id" uuid NOT NULL REFERENCES "accounts"("id"),
	"granted_by" uuid NOT NULL REFERENCES "accounts"("id"),
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS "uq_drive_access_grants_business_account" ON "drive_access_grants" ("business_id","account_id");
